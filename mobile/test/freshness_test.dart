import 'package:flutter_test/flutter_test.dart';
import 'package:familia_localizacao/features/map/freshness.dart';

void main() {
  test('relativo', () {
    expect(relativo(-5000), 'agora');
    expect(relativo(0), 'agora');
    expect(relativo(89 * 1000), 'agora');
    expect(relativo(90 * 1000), 'há 1 min');
    expect(relativo(59 * 60 * 1000), 'há 59 min');
    expect(relativo(60 * 60 * 1000), 'há 1 h');
    expect(relativo(24 * 3600 * 1000), 'há 1 d');
  });
  test('nivel', () {
    expect(nivel(60 * 1000), Freshness.recente);
    expect(nivel(5 * 60 * 1000), Freshness.atrasada);
    expect(nivel(20 * 60 * 1000), Freshness.antiga);
  });
}
