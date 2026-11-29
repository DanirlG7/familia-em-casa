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

  test('parseLiveBuses extrai e ordena veículos válidos do Ponto.OS', () {
    final buses = parseLiveBuses({
      'data': [
        {
          'id': '1170_2104',
          'prefixoVeiculo': '2104',
          'placaVeiculo': 'RRW8C96',
          'gps': {'latitude': -15.61415, 'longitude': -56.10919},
          'velocidadeAtual': 25.4,
          'orientacaoInt': 212,
          'pontoMaisProximo': 'FEIRA DO PORTO II',
          'sinotico': {
            'idLinha': 'lin319',
            'numeroLinha': '319',
            'nomeLinha': 'TRES BARRAS / PORTO',
            'nomeTrajeto': 'Altos da Gloria',
            'percentTrajeto': 97,
          },
        },
        {
          'id': '1170_1121',
          'prefixoVeiculo': '1121',
          'gps': {
            'coordinates': [-56.0339, -15.5746]
          },
          'velocidadeAtual': 4,
          'sinotico': {'idLinha': 'lin308', 'numeroLinha': '308', 'nomeLinha': 'TERM. CPA 3'},
        },
        {'id': 'invalido', 'gps': <String, dynamic>{}},
      ],
    });
    expect(buses.length, 2);
    expect(buses.first.numeroLinha, '308');
    expect(buses.last.numeroLinha, '319');
    expect(buses.last.speedKmh, 25);
    expect(buses.last.pontoMaisProximo, 'FEIRA DO PORTO II');
  });

  test('decodePolyline e formatMinutesToHHMM convertem corretamente', () {
    final pts = decodePolyline('_p~iF~ps|U_ulLnnqC_mqNvxq`@');
    expect(pts.length, 3);
    expect(pts.first.latitude, closeTo(38.5, 0.0001));
    expect(pts.first.longitude, closeTo(-120.2, 0.0001));
    expect(pts.last.latitude, closeTo(43.252, 0.0001));

    expect(formatMinutesToHHMM(290), '04:50');
    expect(formatMinutesToHHMM(1450), '00:10');
  });

  test('parseBusNetwork mapeia lines, stops e trajetos', () {
    final net = parseBusNetwork({
      'v': 1,
      'lines': [
        ['lin308', '308', 'TERM. CPA 3 / RIBEIRÃO DO LIPA']
      ],
      'stops': [
        ['s1', 'TERMINAL CPA 3', -15.55, -56.04, 'Av. Cpa'],
        ['s2', 'ANTARCTICA', -15.58, -56.11, 'Av. Antartica'],
      ],
      'trajetos': [
        {
          'id': 'traj1',
          'l': 0,
          's': 'ida',
          'headsign': 'Term CPA 3',
          'ag': 'VPAR',
          'km': 21.9,
          'min': 77,
          'p': [0, 1, 999],
          'poly': '_p~iF~ps|U_ulLnnqC',
          'h': {
            'u': [300, 360],
            's': [330],
            'd': [400]
          },
        }
      ],
    });
    expect(net, isNotNull);
    expect(net!.lines.first.numero, '308');
    expect(net.trajetos.first.stopIndices, [0, 1]);
    expect(net.trajetos.first.horariosUteis, [300, 360]);
  });
}
