import 'package:flutter_test/flutter_test.dart';
import 'package:familia_localizacao/features/map/bus_stops_service.dart';
import 'package:familia_localizacao/features/map/geocoding_service.dart';
import 'package:familia_localizacao/features/map/map_people_controller.dart';

void main() {
  test('coordCacheKey agrupa coordenadas próximas (~55 m)', () {
    expect(coordCacheKey(-15.6014, -56.0979), '-31203,-112196');
    expect(coordCacheKey(-15.60141, -56.09791), '-31203,-112196');
  });

  test('formatTomTomAddress formata rua e bairro', () {
    final addr = formatTomTomAddress({
      'addresses': [
        {
          'address': {
            'streetNameAndNumber': 'Rua Treze de Junho, 483',
            'municipalitySubdivision': 'Centro Sul',
            'municipality': 'Cuiabá',
          }
        }
      ]
    });
    expect(addr, 'Rua Treze de Junho, 483 — Centro Sul');
    expect(formatTomTomAddress({'addresses': []}), isNull);
  });

  test('formatNominatimAddress formata resposta OSM', () {
    final addr = formatNominatimAddress({
      'address': {
        'road': 'Av. Historiador Rubens de Mendonça',
        'house_number': '1000',
        'suburb': 'Bosque da Saúde',
      }
    });
    expect(addr, 'Av. Historiador Rubens de Mendonça, 1000 — Bosque da Saúde');
    expect(formatNominatimAddress(<String, dynamic>{}), isNull);
  });

  test('computeSpeedKmh trata jitter, intervalo inválido e velocidade válida', () {
    // Jitter < 25m -> 0 km/h
    expect(
      computeSpeedKmh(-15.6014, -56.0979, 1000000, -15.60145, -56.0979, 1015000),
      0.0,
    );
    // Intervalo curto (<5s) -> null
    expect(
      computeSpeedKmh(-15.6014, -56.0979, 1000000, -15.595, -56.0979, 1002000),
      isNull,
    );
    // Salto irreal (>= 160 km/h) -> null
    expect(
      computeSpeedKmh(-15.6014, -56.0979, 1000000, -15.5, -56.0979, 1010000),
      isNull,
    );
    // Velocidade realista (~30 km/h)
    final v = computeSpeedKmh(-15.6014, -56.0979, 1000000, -15.59915, -56.0979, 1030000);
    expect(v, isNotNull);
    expect(v!, inInclusiveRange(25.0, 35.0));
  });

  test('parseOverpassBusStops extrai paradas válidas', () {
    final stops = parseOverpassBusStops({
      'elements': [
        {
          'type': 'node',
          'id': 1692052786,
          'lat': -15.60666,
          'lon': -56.09869,
          'tags': {'highway': 'bus_stop', 'name': 'Prainha', 'shelter': 'yes', 'bench': 'yes'}
        },
        {
          'type': 'node',
          'id': 1746211740,
          'lat': -15.59629,
          'lon': -56.09291,
          'tags': {'highway': 'bus_stop'}
        },
        {'type': 'way', 'id': 123}
      ]
    });
    expect(stops.length, 2);
    expect(stops.first.name, 'Prainha');
    expect(stops.first.shelter, isTrue);
    expect(stops.last.name, isNull);
  });
}
