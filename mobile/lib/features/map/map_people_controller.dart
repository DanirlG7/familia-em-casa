import 'dart:async';
import 'dart:math' as math;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

/// Calcula velocidade aproximada (km/h) entre duas leituras consecutivas no cliente.
double? computeSpeedKmh(
  double lat1,
  double lng1,
  int ts1,
  double lat2,
  double lng2,
  int ts2,
) {
  final dtMs = ts2 - ts1;
  if (dtMs < 5000 || dtMs > 180000) return null;

  const r = 6371000.0;
  double toRad(double deg) => deg * math.pi / 180.0;
  final dLat = toRad(lat2 - lat1);
  final dLng = toRad(lng2 - lng1);
  final a = math.pow(math.sin(dLat / 2), 2) +
      math.cos(toRad(lat1)) * math.cos(toRad(lat2)) * math.pow(math.sin(dLng / 2), 2);
  final dist = 2 * r * math.atan2(math.sqrt(a), math.sqrt(1 - a));

  if (dist < 25) return 0.0;
  final kmh = (dist / (dtMs / 1000.0)) * 3.6;
  if (!kmh.isFinite || kmh >= 160) return null;
  return kmh.roundToDouble();
}

class Person {
  const Person({
    required this.uid,
    required this.nome,
    required this.isMe,
    this.lat,
    this.lng,
    this.tsMs,
    this.acc,
    this.speedKmh,
  });

  final String uid;
  final String nome;
  final bool isMe;
  final double? lat;
  final double? lng;
  final int? tsMs;
  final double? acc;
  final double? speedKmh;

  bool get hasLocation => lat != null && lng != null && tsMs != null;

  Person withName(String n) => Person(
        uid: uid,
        nome: n,
        isMe: isMe,
        lat: lat,
        lng: lng,
        tsMs: tsMs,
        acc: acc,
        speedKmh: speedKmh,
      );

  Person withLoc(Loc? l, {double? speedKmh}) => Person(
        uid: uid,
        nome: nome,
        isMe: isMe,
        lat: l?.lat,
        lng: l?.lng,
        tsMs: l?.ts,
        acc: l?.acc,
        speedKmh: l == null ? null : (speedKmh ?? this.speedKmh),
      );
}

class Loc {
  const Loc(this.lat, this.lng, this.ts, this.acc);
  final double lat;
  final double lng;
  final int ts;
  final double? acc;
}

class _Arrival {
  const _Arrival(this.ts, this.nome);
  final int ts;
  final String nome;
}

Loc? _parseLoc(Object? v) {
  if (v is! Map) return null;
  final lat = v['lat'], lng = v['lng'], ts = v['ts'];
  if (lat is! num || lng is! num || ts is! num) return null;
  final acc = v['acc'];
  return Loc(lat.toDouble(), lng.toDouble(), ts.toInt(), acc is num ? acc.toDouble() : null);
}

_Arrival? _parseArrival(Object? v) {
  if (v is! Map) return null;
  final ts = v['ts'], nome = v['nome'];
  if (ts is! num || nome is! String) return null;
  return _Arrival(ts.toInt(), nome);
}

/// Reúne as pessoas que compartilham comigo (+ eu), a última posição de cada uma
/// e os avisos de chegada. O banco só entrega dados de quem me autorizou E está Ativo.
class MapPeopleController extends ChangeNotifier {
  MapPeopleController({FirebaseDatabase? db, FirebaseAuth? auth})
      : _db = db ?? FirebaseDatabase.instance,
        _auth = auth ?? FirebaseAuth.instance;

  final FirebaseDatabase _db;
  final FirebaseAuth _auth;

  /// Chamado quando um familiar chega em casa (evento recente).
  void Function(String nome, int tsMs)? onArrival;

  final Map<String, Person> people = {};
  final Map<String, List<StreamSubscription<dynamic>>> _subs = {};
  final Map<String, int> _lastArrival = {};
  final Map<String, int> _lastLoggedView = {};
  final Map<String, Loc> _prevLoc = {};
  StreamSubscription<DatabaseEvent>? _ownersSub;
  StreamSubscription<DatabaseEvent>? _offsetSub;
  int _offsetMs = 0;
  bool _disposed = false;

  void _logViewIfDue(String targetUid, String targetNome) {
    if (targetUid == _uid) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final last = _lastLoggedView[targetUid] ?? 0;
    if (now - last > 120000) {
      _lastLoggedView[targetUid] = now;
      final key = _db.ref('audit_views').push().key;
      if (key != null) {
        final meuNome = _auth.currentUser?.displayName ?? _auth.currentUser?.email ?? 'Familiar';
        _db.ref('audit_views/$key').set({
          'viewerUid': _uid,
          'viewerNome': meuNome,
          'targetUid': targetUid,
          'targetNome': targetNome,
          'plataforma': 'Android',
          'ts': ServerValue.timestamp,
        }).catchError((_) {});
      }
    }
  }

  String get _uid => _auth.currentUser!.uid;

  /// Hora do servidor, para a idade da posição não depender do relógio do celular.
  int get serverNowMs => DateTime.now().millisecondsSinceEpoch + _offsetMs;

  /// Eu primeiro, depois por nome.
  List<Person> get sorted {
    final l = people.values.toList();
    l.sort((a, b) {
      if (a.isMe != b.isMe) return a.isMe ? -1 : 1;
      return a.nome.toLowerCase().compareTo(b.nome.toLowerCase());
    });
    return l;
  }

  void start() {
    _offsetSub = _db.ref('.info/serverTimeOffset').onValue.listen((e) {
      final v = e.snapshot.value;
      if (v is num) {
        _offsetMs = v.toInt();
        _notify();
      }
    }, onError: (_) {});

    _track(_uid, isMe: true);
    _ownersSub = _db.ref('shared_with_me/$_uid').onValue.listen((e) {
      final v = e.snapshot.value;
      _sync(v is Map ? v.keys.cast<String>().toSet() : <String>{});
    }, onError: (_) {});
  }

  void _sync(Set<String> owners) {
    final atuais = people.keys.where((k) => k != _uid).toSet();
    for (final saiu in atuais.difference(owners)) {
      _untrack(saiu);
    }
    for (final novo in owners.difference(atuais)) {
      _track(novo, isMe: false);
    }
    _notify();
  }

  void _track(String uid, {required bool isMe}) {
    people[uid] = Person(uid: uid, nome: isMe ? 'Eu' : 'Familiar', isMe: isMe);
    final subs = <StreamSubscription<dynamic>>[
      _watch<Loc>('locations/$uid', _parseLoc).listen((loc) {
        final p = people[uid];
        if (p == null) return;
        double? speed;
        if (loc != null) {
          final prev = _prevLoc[uid];
          if (prev != null && loc.ts != prev.ts) {
            speed = computeSpeedKmh(prev.lat, prev.lng, prev.ts, loc.lat, loc.lng, loc.ts);
          }
          _prevLoc[uid] = loc;
        } else {
          _prevLoc.remove(uid);
        }
        people[uid] = p.withLoc(loc, speedKmh: speed);
        if (!isMe && loc != null) {
          _logViewIfDue(uid, p.nome);
        }
        _notify();
      }),
    ];
    if (!isMe) {
      subs.add(_db.ref('users/$uid/nome').onValue.listen((e) {
        final n = e.snapshot.value;
        final p = people[uid];
        if (p == null || n is! String) return;
        people[uid] = p.withName(n);
        _notify();
      }, onError: (_) {}));

      subs.add(_watch<_Arrival>('arrivals/$uid', _parseArrival).listen((a) {
        if (a == null || _lastArrival[uid] == a.ts) return;
        _lastArrival[uid] = a.ts;
        // Evento antigo (ex.: app acabou de abrir): não notifica de novo.
        if (serverNowMs - a.ts > 3 * 60 * 1000) return;
        onArrival?.call(a.nome, a.ts);
      }));
    }
    _subs[uid] = subs;
  }

  void _untrack(String uid) {
    for (final s in _subs.remove(uid) ?? const <StreamSubscription<dynamic>>[]) {
      s.cancel();
    }
    _lastArrival.remove(uid);
    _prevLoc.remove(uid);
    people.remove(uid);
  }

  /// Quando a pessoa pausa ou me remove, o banco nega a leitura e a escuta termina
  /// com erro. Isso vira "sem dado" e tentamos de novo a cada poucos segundos, para
  /// voltar sozinho quando ela retomar.
  Stream<T?> _watch<T>(String path, T? Function(Object?) parse) async* {
    while (true) {
      try {
        await for (final e in _db.ref(path).onValue) {
          yield parse(e.snapshot.value);
        }
      } catch (_) {
        yield null;
      }
      await Future<void>.delayed(const Duration(seconds: 6));
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _ownersSub?.cancel();
    _offsetSub?.cancel();
    for (final l in _subs.values) {
      for (final s in l) {
        s.cancel();
      }
    }
    _subs.clear();
    super.dispose();
  }
}
