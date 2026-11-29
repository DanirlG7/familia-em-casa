import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../core/map_config.dart';

/// Chave de grade aproximada (~55 m) para cache de endereços.
String coordCacheKey(double lat, double lng) =>
    '${(lat * 2000).round()},${(lng * 2000).round()}';

String? _cleanText(Object? v) {
  if (v is! String) return null;
  final trimmed = v.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// Formata endereço retornado pela API de geocodificação reversa da TomTom.
String? formatTomTomAddress(Map<String, dynamic> json) {
  final addresses = json['addresses'];
  if (addresses is! List || addresses.isEmpty) return null;
  final first = addresses.first;
  if (first is! Map) return null;
  final addr = first['address'];
  if (addr is! Map) return null;

  final streetPart = _cleanText(addr['streetNameAndNumber']) ??
      _cleanText(addr['streetName']) ??
      _cleanText(addr['street']);
  final areaPart = _cleanText(addr['municipalitySubdivision']) ??
      _cleanText(addr['municipality']);

  final parts = [
    if (streetPart != null) streetPart,
    if (areaPart != null) areaPart,
  ];
  if (parts.isNotEmpty) return parts.join(' — ');
  return _cleanText(addr['freeformAddress']);
}

/// Formata endereço retornado pelo Nominatim (OpenStreetMap).
String? formatNominatimAddress(Map<String, dynamic> json) {
  final addr = json['address'];
  if (addr is! Map) return _cleanText(json['display_name']);

  final road = _cleanText(addr['road']) ??
      _cleanText(addr['pedestrian']) ??
      _cleanText(addr['neighbourhood']);
  final houseNumber = _cleanText(addr['house_number']);
  final streetPart =
      road == null ? null : (houseNumber != null ? '$road, $houseNumber' : road);
  final areaPart = _cleanText(addr['suburb']) ??
      _cleanText(addr['neighbourhood']) ??
      _cleanText(addr['city_district']) ??
      _cleanText(addr['city']) ??
      _cleanText(addr['town']);

  final parts = [
    if (streetPart != null) streetPart,
    if (areaPart != null && areaPart != road) areaPart,
  ];
  if (parts.isNotEmpty) return parts.join(' — ');
  return _cleanText(json['display_name']);
}

/// Resolve nomes de ruas e bairros via TomTom (com fallback Nominatim) e cache em memória.
class GeocodingService {
  GeocodingService({http.Client? client, String? tomtomKey})
      : _client = client ?? http.Client(),
        _tomtomKey = tomtomKey ?? kTomTomKey;

  static final GeocodingService instance = GeocodingService();

  final http.Client _client;
  final String _tomtomKey;
  final Map<String, String?> _cache = {};
  final Map<String, Future<String?>> _inFlight = {};

  Future<String?> lookup(double lat, double lng) {
    final key = coordCacheKey(lat, lng);
    if (_cache.containsKey(key)) return Future.value(_cache[key]);

    final existing = _inFlight[key];
    if (existing != null) return existing;

    final future = _fetch(lat, lng, key).whenComplete(() {
      _inFlight.remove(key);
    });
    _inFlight[key] = future;
    return future;
  }

  Future<String?> _fetch(double lat, double lng, String key) async {
    var anySucceeded = false;

    if (_tomtomKey.isNotEmpty) {
      try {
        final uri = Uri.parse(
          'https://api.tomtom.com/search/2/reverseGeocode/$lat,$lng.json?key=${Uri.encodeQueryComponent(_tomtomKey)}&language=pt-BR',
        );
        final res = await _client.get(uri).timeout(const Duration(seconds: 8));
        if (res.statusCode == 200) {
          anySucceeded = true;
          final parsed = jsonDecode(res.body);
          if (parsed is Map<String, dynamic>) {
            final formatted = formatTomTomAddress(parsed);
            if (formatted != null) {
              _cache[key] = formatted;
              return formatted;
            }
          }
        }
      } catch (_) {}
    }

    try {
      final nomUri = Uri.parse(
        'https://nominatim.openstreetmap.org/reverse?format=jsonv2&lat=$lat&lon=$lng&accept-language=pt-BR',
      );
      final res = await _client.get(nomUri, headers: {
        'User-Agent': 'FamiliaEmCasa/1.2 (mobile)',
      }).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200) {
        anySucceeded = true;
        final parsed = jsonDecode(res.body);
        if (parsed is Map<String, dynamic>) {
          final formatted = formatNominatimAddress(parsed);
          if (formatted != null) {
            _cache[key] = formatted;
            return formatted;
          }
        }
      }
    } catch (_) {}

    if (anySucceeded) _cache[key] = null;
    return null;
  }
}
