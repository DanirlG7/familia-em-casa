import 'package:flutter_test/flutter_test.dart';
import 'package:familia_localizacao/features/home_alert/arrival_detector.dart';

// 0,001° de latitude ≈ 111 m.
const homeLat = -15.6, homeLng = -56.09;
bool step(ArrivalDetector d, double dLat, {double acc = 10, DateTime? now}) =>
    d.update(lat: homeLat + dLat, lng: homeLng, acc: acc, homeLat: homeLat, homeLng: homeLng, raio: 100, now: now);

void main() {
  test('distância (haversine)', () {
    expect(distanciaMetros(homeLat, homeLng, homeLat + 0.001, homeLng), closeTo(111, 2));
    expect(distanciaMetros(homeLat, homeLng, homeLat, homeLng), 0);
  });

  test('chega: fora -> dentro (2 posições seguidas)', () {
    final d = ArrivalDetector();
    expect(step(d, 0.004), isFalse); // 444 m, fora
    expect(step(d, 0.0005), isFalse); // 55 m, 1ª dentro
    expect(step(d, 0.0004), isTrue); // 2ª dentro -> chegou
    expect(step(d, 0.0003), isFalse); // continua em casa: não repete
  });

  test('abrir o app já em casa não dispara', () {
    final d = ArrivalDetector();
    for (var i = 0; i < 5; i++) {
      expect(step(d, 0.0003), isFalse);
    }
  });

  test('faixa de histerese não conta como "fora"', () {
    final d = ArrivalDetector();
    expect(step(d, 0.0012), isFalse); // 133 m: entre raio e 1,5x raio
    expect(step(d, 0.0005), isFalse);
    expect(step(d, 0.0005), isFalse);
  });

  test('posição imprecisa é ignorada', () {
    final d = ArrivalDetector();
    expect(step(d, 0.004), isFalse);
    expect(step(d, 0.0003, acc: 500), isFalse);
    expect(step(d, 0.0003, acc: 500), isFalse);
    expect(step(d, 0.0003), isFalse); // só 1 confiável
    expect(step(d, 0.0003), isTrue);
  });

  test('um único ponto dentro (ruído de GPS) não dispara', () {
    final d = ArrivalDetector();
    expect(step(d, 0.004), isFalse);
    expect(step(d, 0.0003), isFalse);
    expect(step(d, 0.004), isFalse); // voltou para fora
    expect(step(d, 0.0003), isFalse);
  });

  test('cooldown evita aviso repetido', () {
    final d = ArrivalDetector(cooldown: const Duration(minutes: 20));
    final t0 = DateTime(2026, 1, 1, 18);
    step(d, 0.004, now: t0);
    step(d, 0.0003, now: t0);
    expect(step(d, 0.0003, now: t0), isTrue);
    // sai e volta em 5 min
    step(d, 0.004, now: t0.add(const Duration(minutes: 3)));
    step(d, 0.0003, now: t0.add(const Duration(minutes: 5)));
    expect(step(d, 0.0003, now: t0.add(const Duration(minutes: 5))), isFalse);
    // sai e volta depois de 30 min
    step(d, 0.004, now: t0.add(const Duration(minutes: 28)));
    step(d, 0.0003, now: t0.add(const Duration(minutes: 30)));
    expect(step(d, 0.0003, now: t0.add(const Duration(minutes: 30))), isTrue);
  });

  test('reset exige voltar a ser visto fora', () {
    final d = ArrivalDetector();
    step(d, 0.004);
    d.reset();
    expect(step(d, 0.0003), isFalse);
    expect(step(d, 0.0003), isFalse);
  });
}
