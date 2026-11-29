import 'dart:convert';

import 'package:http/http.dart' as http;

class BusStop {
  const BusStop({
    required this.id,
    required this.lat,
    required this.lng,
    this.name,
    this.shelter = false,
    this.bench = false,
  });

  final String id;
  final double lat;
  final double lng;
  final String? name;
  final bool shelter;
  final bool bench;
}

/// Converte resposta JSON da Overpass API em lista de paradas de ônibus.
List<BusStop> parseOverpassBusStops(Map<String, dynamic> json) {
  final elements = json['elements'];
  if (elements is! List) return const [];

  final stops = <BusStop>[];
  for (final item in elements) {
    if (item is! Map) continue;
    if (item['type'] != 'node') continue;
    final lat = item['lat'];
    final lon = item['lon'];
    if (lat is! num || lon is! num) continue;

    final tags = item['tags'] is Map ? item['tags'] as Map : const <dynamic, dynamic>{};
    final rawName = tags['name'];
    final name = rawName is String && rawName.trim().isNotEmpty ? rawName.trim() : null;

    stops.add(BusStop(
      id: '${item['id'] ?? '${lat}_$lon'}',
      lat: lat.toDouble(),
      lng: lon.toDouble(),
      name: name,
      shelter: tags['shelter'] == 'yes',
      bench: tags['bench'] == 'yes',
    ));
  }
  return stops;
}

/// Carrega paradas de ônibus reais do OpenStreetMap com cache em memória (~440 m).
class BusStopsService {
  BusStopsService({http.Client? client}) : _client = client ?? http.Client();

  static final BusStopsService instance = BusStopsService();

  final http.Client _client;
  final Map<String, List<BusStop>> _cache = {};
  final Map<String, Future<List<BusStop>>> _inFlight = {};

  Future<List<BusStop>> fetchNearby(double lat, double lng) {
    final gridKey = '${(lat * 250).round()},${(lng * 250).round()}';
    if (_cache.containsKey(gridKey)) return Future.value(_cache[gridKey]!);

    final existing = _inFlight[gridKey];
    if (existing != null) return existing;

    final future = _query(lat, lng, gridKey).whenComplete(() {
      _inFlight.remove(gridKey);
    });
    _inFlight[gridKey] = future;
    return future;
  }

  Future<List<BusStop>> _query(double lat, double lng, String gridKey) async {
    final query =
        '[out:json][timeout:15];node["highway"="bus_stop"](around:800,${lat.toStringAsFixed(5)},${lng.toStringAsFixed(5)});out body 30;';
    try {
      final res = await _client.post(
        Uri.parse('https://overpass-api.de/api/interpreter'),
        headers: {
          'Content-Type': 'application/x-www-form-urlencoded',
          'User-Agent': 'FamiliaEmCasa/1.2 (mobile)',
        },
        body: {'data': query},
      ).timeout(const Duration(seconds: 12));

      if (res.statusCode == 200) {
        final parsed = jsonDecode(res.body);
        if (parsed is Map<String, dynamic>) {
          final stops = parseOverpassBusStops(parsed);
          _cache[gridKey] = stops;
          return stops;
        }
      }
    } catch (_) {}
    return const [];
  }
}
