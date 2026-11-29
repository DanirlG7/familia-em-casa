import 'dart:math' as math;

/// Distância em metros entre dois pontos (fórmula de haversine).
double distanciaMetros(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371000.0;
  final p1 = lat1 * math.pi / 180;
  final p2 = lat2 * math.pi / 180;
  final dp = (lat2 - lat1) * math.pi / 180;
  final dl = (lng2 - lng1) * math.pi / 180;
  final a = math.sin(dp / 2) * math.sin(dp / 2) +
      math.cos(p1) * math.cos(p2) * math.sin(dl / 2) * math.sin(dl / 2);
  return 2 * r * math.asin(math.min(1.0, math.sqrt(a)));
}

/// Decide quando houve uma CHEGADA (não apenas "estar" em casa).
/// Regras para evitar alarmes falsos:
/// - só conta se a pessoa foi vista FORA (mais de 1,5x o raio) antes;
/// - exige [confirmFixes] posições seguidas dentro do raio;
/// - ignora posições imprecisas (acc > [maxAccuracy]);
/// - não repete antes de [cooldown].
/// Ao abrir o app já em casa, não dispara.
class ArrivalDetector {
  ArrivalDetector({
    this.cooldown = const Duration(minutes: 20),
    this.confirmFixes = 2,
    this.maxAccuracy = 150,
  });

  final Duration cooldown;
  final int confirmFixes;
  final double maxAccuracy;

  bool _sawOutside = false;
  int _inside = 0;
  DateTime? _lastFired;

  void reset() {
    _sawOutside = false;
    _inside = 0;
  }

  /// Retorna true quando acabou de chegar.
  bool update({
    required double lat,
    required double lng,
    required double acc,
    required double homeLat,
    required double homeLng,
    required double raio,
    DateTime? now,
  }) {
    if (acc > maxAccuracy) return false;
    final t = now ?? DateTime.now();
    final d = distanciaMetros(lat, lng, homeLat, homeLng);

    if (d > raio * 1.5) {
      _sawOutside = true;
      _inside = 0;
      return false;
    }
    if (d > raio) {
      _inside = 0; // faixa de histerese
      return false;
    }
    if (!_sawOutside) return false;

    _inside++;
    if (_inside < confirmFixes) return false;

    _sawOutside = false;
    _inside = 0;
    if (_lastFired != null && t.difference(_lastFired!) < cooldown) return false;
    _lastFired = t;
    return true;
  }
}
