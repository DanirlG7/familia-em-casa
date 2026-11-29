import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import 'location_source.dart';

enum ShareStatus { encerrado, pausado, ativo }

ShareStatus parseStatus(Object? v) {
  switch (v) {
    case 'ativo':
      return ShareStatus.ativo;
    case 'pausado':
      return ShareStatus.pausado;
    default:
      return ShareStatus.encerrado;
  }
}

/// Controla iniciar / pausar / encerrar o PRÓPRIO compartilhamento.
/// - Só envia posições com status "ativo".
/// - Pausar e encerrar param o GPS e apagam a posição guardada (só existe a atual).
class ShareController extends ChangeNotifier {
  ShareController({
    required this.source,
    FirebaseDatabase? db,
    FirebaseAuth? auth,
    this.minInterval = const Duration(seconds: 10),
    this.heartbeat = const Duration(seconds: 60),
  })  : _db = db ?? FirebaseDatabase.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final LocationSource source;
  final Duration minInterval;
  final Duration heartbeat;
  final FirebaseDatabase _db;
  final FirebaseAuth _auth;

  ShareStatus status = ShareStatus.encerrado;
  bool busy = false;
  String? error;
  bool canOpenSettings = false;
  DateTime? lastSent;

  StreamSubscription<LocationFix>? _sub;
  StreamSubscription<DatabaseEvent>? _statusSub;
  Timer? _heartbeatTimer;
  LocationFix? _lastFix;
  DateTime? _lastWrite;
  bool _sending = false;
  bool _disposed = false;
  final _fixes = StreamController<LocationFix>.broadcast();

  /// Cada posição recebida do GPS (usada pelo aviso de chegada).
  Stream<LocationFix> get fixes => _fixes.stream;
  LocationFix? get lastFix => _lastFix;

  String get _uid => _auth.currentUser!.uid;

  /// Chamado ao abrir o app: se estava ativo, tenta retomar; se não der, pausa.
  Future<void> init() async {
    try {
      final snap = await _db.ref('sharing/$_uid/status').get();
      final s = parseStatus(snap.value);
      if (s == ShareStatus.ativo) {
        try {
          await _begin(interactive: false);
        } on LocationFailure catch (e) {
          await _stop(ShareStatus.pausado);
          error = '${e.message} Seu compartilhamento foi pausado.';
        }
      } else {
        status = s;
      }
    } on FirebaseException {
      // Sem conexão agora: mantém "encerrado" localmente.
    }
    _notify();
  }

  /// Iniciar (ou retomar). A confirmação do usuário é feita na interface.
  Future<void> start() async {
    if (busy || status == ShareStatus.ativo) return;
    busy = true;
    error = null;
    canOpenSettings = false;
    _notify();
    try {
      await _begin();
    } on LocationFailure catch (e) {
      error = e.message;
      canOpenSettings = e.canOpenSettings;
    } on FirebaseException {
      await _cancelStream();
      error = 'Não foi possível iniciar. Verifique a conexão.';
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<void> pause() => _change(ShareStatus.pausado);
  Future<void> end() => _change(ShareStatus.encerrado);

  /// Ao sair da conta: para de enviar e apaga a posição.
  Future<void> stopForSignOut() async {
    if (status == ShareStatus.ativo) {
      try {
        await _stop(ShareStatus.pausado);
      } catch (_) {}
    } else {
      await _cancelStream();
    }
  }

  Future<void> _begin({bool interactive = true}) async {
    await source.prepare(interactive: interactive);
    // Primeiro o status (as regras só aceitam posição com "ativo"), depois o GPS.
    await _db.ref('sharing/$_uid/status').set(ShareStatus.ativo.name);
    status = ShareStatus.ativo;
    _lastWrite = null;
    _sub = source.positions().listen(_onFix, onError: _onStreamError);
    // Se o status mudar por fora (ex.: painel web pausou/encerrou), para o GPS aqui também.
    _statusSub = _db.ref('sharing/$_uid/status').onValue.listen((e) {
      final s = parseStatus(e.snapshot.value);
      if (status == ShareStatus.ativo && s != ShareStatus.ativo) _remoteStop(s);
    }, onError: (_) {});
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 20), (_) => _beat());
  }

  Future<void> _change(ShareStatus next) async {
    if (busy) return;
    busy = true;
    error = null;
    _notify();
    try {
      await _stop(next);
    } on FirebaseException {
      error = 'Parou de enviar, mas não foi possível atualizar o status (sem conexão?).';
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<void> _stop(ShareStatus next) async {
    await _cancelStream();
    status = next; // para qualquer envio em andamento ser ignorado
    lastSent = null;
    _lastFix = null;
    await _db.ref().update({
      'sharing/$_uid/status': next.name,
      'locations/$_uid': null,
      'arrivals/$_uid': null,
    });
  }

  Future<void> _remoteStop(ShareStatus s) async {
    await _cancelStream();
    status = s;
    lastSent = null;
    _lastFix = null;
    error = s == ShareStatus.pausado
        ? 'Compartilhamento pausado em outro dispositivo.'
        : 'Compartilhamento encerrado em outro dispositivo.';
    _notify();
  }

  Future<void> _cancelStream() async {
    await _statusSub?.cancel();
    _statusSub = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    await _sub?.cancel();
    _sub = null;
  }

  void _onFix(LocationFix fix) {
    _lastFix = fix;
    if (!_fixes.isClosed) _fixes.add(fix);
    final agora = DateTime.now();
    if (_lastWrite != null && agora.difference(_lastWrite!) < minInterval) return;
    _write(fix);
  }

  void _beat() {
    // Parado no mesmo lugar o sistema não envia posições novas; renova o horário.
    final fix = _lastFix;
    if (fix == null || _lastWrite == null) return;
    if (DateTime.now().difference(_lastWrite!) >= heartbeat) _write(fix);
  }

  Future<void> _write(LocationFix fix) async {
    if (_sending || status != ShareStatus.ativo) return;
    _sending = true;
    _lastWrite = DateTime.now();
    try {
      await _db.ref('locations/$_uid').set({
        'lat': fix.lat,
        'lng': fix.lng,
        'acc': fix.acc,
        'ts': ServerValue.timestamp, // horário do servidor, não do celular
      });
      lastSent = DateTime.now();
      error = null;
    } on FirebaseException {
      if (status == ShareStatus.ativo) error = 'Falha ao enviar a posição. Tentando de novo.';
    } finally {
      _sending = false;
      _notify();
    }
  }

  void _onStreamError(Object e) {
    error = 'O GPS parou de responder. Verifique a localização do celular.';
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _fixes.close();
    _heartbeatTimer?.cancel();
    _statusSub?.cancel();
    _sub?.cancel();
    super.dispose();
  }
}
