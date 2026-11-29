import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import '../../core/push_service.dart';
import '../location/location_source.dart';
import '../location/share_controller.dart';
import 'arrival_detector.dart';

class Casa {
  const Casa(this.lat, this.lng, this.raio);
  final double lat;
  final double lng;
  final double raio;
}

Casa? _parseCasa(Object? v) {
  if (v is! Map) return null;
  final lat = v['lat'], lng = v['lng'], raio = v['raio'];
  if (lat is! num || lng is! num || raio is! num) return null;
  return Casa(lat.toDouble(), lng.toDouble(), raio.toDouble());
}

/// Casa + opção "avisar minha família". A chegada é detectada NO CELULAR, a partir
/// das posições que já estão sendo enviadas; só roda com o compartilhamento Ativo.
class HomeAlertController extends ChangeNotifier {
  HomeAlertController({
    required this.share,
    FirebaseDatabase? db,
    FirebaseAuth? auth,
    ArrivalDetector? detector,
  })  : _db = db ?? FirebaseDatabase.instance,
        _auth = auth ?? FirebaseAuth.instance,
        _detector = detector ??
            ArrivalDetector(
              // No modo teste a rota fictícia dá voltas rápidas; cooldown curto.
              cooldown: kFakeLocation ? const Duration(minutes: 1) : const Duration(minutes: 20),
            );

  final ShareController share;
  final FirebaseDatabase _db;
  final FirebaseAuth _auth;
  final ArrivalDetector _detector;

  Casa? casa;
  bool aviso = false;
  bool _disposed = false;

  StreamSubscription<DatabaseEvent>? _casaSub;
  StreamSubscription<DatabaseEvent>? _avisoSub;
  StreamSubscription<LocationFix>? _fixSub;

  String get _uid => _auth.currentUser!.uid;

  void start() {
    _casaSub = _db.ref('home_private/$_uid').onValue.listen((e) {
      casa = _parseCasa(e.snapshot.value);
      _detector.reset();
      _notify();
    }, onError: (_) {});
    _avisoSub = _db.ref('users/$_uid/avisoChegada').onValue.listen((e) {
      aviso = e.snapshot.value == true;
      _notify();
    }, onError: (_) {});
    _fixSub = share.fixes.listen(_onFix);
    share.addListener(_onShare);
  }

  void _onShare() {
    if (share.status != ShareStatus.ativo) _detector.reset();
  }

  void _onFix(LocationFix fix) {
    final c = casa;
    if (!aviso || c == null || share.status != ShareStatus.ativo) return;
    final chegou = _detector.update(
      lat: fix.lat,
      lng: fix.lng,
      acc: fix.acc,
      homeLat: c.lat,
      homeLng: c.lng,
      raio: c.raio,
    );
    if (chegou) _publicar();
  }

  Future<void> _publicar() async {
    final nome = _auth.currentUser?.displayName?.trim();
    try {
      await _db.ref('arrivals/$_uid').set({
        'ts': ServerValue.timestamp,
        'nome': (nome == null || nome.isEmpty) ? 'Alguém da família' : nome,
      });
      // Push para quem está com o app fechado (servidor confere tudo de novo).
      await PushService.instance.notificarChegada();
    } on FirebaseException {
      // Sem conexão ou status mudou: o aviso se perde, sem afetar o resto.
    }
  }

  Future<void> setCasa(double lat, double lng, double raio) async {
    await _db.ref('home_private/$_uid').set({'lat': lat, 'lng': lng, 'raio': raio});
  }

  /// Remover a casa também desliga o aviso.
  Future<void> removeCasa() => _db.ref().update({
        'home_private/$_uid': null,
        'users/$_uid/avisoChegada': false,
      });

  Future<void> setAviso(bool v) async {
    if (v && casa == null) return;
    await _db.ref('users/$_uid/avisoChegada').set(v);
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    share.removeListener(_onShare);
    _casaSub?.cancel();
    _avisoSub?.cancel();
    _fixSub?.cancel();
    super.dispose();
  }
}
