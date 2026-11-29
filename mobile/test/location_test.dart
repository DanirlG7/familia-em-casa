import 'package:flutter_test/flutter_test.dart';
import 'package:familia_localizacao/features/location/location_source.dart';
import 'package:familia_localizacao/features/location/share_controller.dart';

void main() {
  test('rota fictícia sempre dentro de limites válidos', () async {
    final src = FakeLocationSource(interval: Duration.zero);
    expect(src.isFake, isTrue);
    final fixes = await src.positions().take(120).toList();
    for (final f in fixes) {
      expect(f.lat, inInclusiveRange(-90, 90));
      expect(f.lng, inInclusiveRange(-180, 180));
      expect(f.acc, greaterThanOrEqualTo(0));
    }
    // Está em Cuiabá (aprox.)
    expect(fixes.first.lat, closeTo(-15.6, 0.1));
    expect(fixes.first.lng, closeTo(-56.1, 0.1));
  });

  test('offset separa pessoas na rota fictícia', () {
    final a = FakeLocationSource().at(0);
    final b = FakeLocationSource(dLat: 0.001, dLng: -0.001).at(0);
    expect(a.lat == b.lat, isFalse);
  });

  test('parseStatus', () {
    expect(parseStatus('ativo'), ShareStatus.ativo);
    expect(parseStatus('pausado'), ShareStatus.pausado);
    expect(parseStatus('encerrado'), ShareStatus.encerrado);
    expect(parseStatus(null), ShareStatus.encerrado);
    expect(parseStatus('qualquer'), ShareStatus.encerrado);
    expect(ShareStatus.ativo.name, 'ativo'); // o banco depende destes nomes
  });
}
