import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

const String kPontoOsVehiclesUrl = 'https://api.pontoos.com.br/api/veiculos';
const String kPontoOsRedeUrl = 'https://pontoos.com.br/data/rede.json';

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

class LiveBus {
  const LiveBus({
    required this.id,
    required this.prefixo,
    required this.lat,
    required this.lng,
    required this.speedKmh,
    required this.heading,
    required this.idLinha,
    required this.numeroLinha,
    required this.nomeLinha,
    required this.idTrajeto,
    this.placa,
    this.updatedAt,
    this.empresa,
    this.pontoMaisProximo,
    this.nomeTrajeto,
    this.sentido,
    this.percentTrajeto,
    this.partidaProgramada,
    this.previsaoChegada,
  });

  final String id;
  final String prefixo;
  final String? placa;
  final double lat;
  final double lng;
  final int speedKmh;
  final int heading;
  final String? updatedAt;
  final String? empresa;
  final String? pontoMaisProximo;
  final String idLinha;
  final String numeroLinha;
  final String nomeLinha;
  final String idTrajeto;
  final String? nomeTrajeto;
  final String? sentido;
  final int? percentTrajeto;
  final String? partidaProgramada;
  final String? previsaoChegada;
}

class BusLineInfo {
  const BusLineInfo({
    required this.id,
    required this.numero,
    required this.nome,
  });

  final String id;
  final String numero;
  final String nome;
}

class BusNetworkStop {
  const BusNetworkStop({
    required this.id,
    required this.nome,
    required this.lat,
    required this.lng,
    this.endereco,
  });

  final String id;
  final String nome;
  final double lat;
  final double lng;
  final String? endereco;
}

class BusTrajetoInfo {
  const BusTrajetoInfo({
    required this.id,
    required this.lineIndex,
    required this.idLinha,
    required this.numeroLinha,
    required this.nomeLinha,
    required this.sentido,
    required this.stopIndices,
    required this.poly,
    required this.horariosUteis,
    required this.horariosSabado,
    required this.horariosDomingo,
    this.headsign,
    this.empresa,
    this.km,
    this.min,
  });

  final String id;
  final int lineIndex;
  final String idLinha;
  final String numeroLinha;
  final String nomeLinha;
  final String sentido;
  final String? headsign;
  final String? empresa;
  final double? km;
  final int? min;
  final List<int> stopIndices;
  final String poly;
  final List<int> horariosUteis;
  final List<int> horariosSabado;
  final List<int> horariosDomingo;
}

class BusNetwork {
  const BusNetwork({
    required this.lines,
    required this.stops,
    required this.trajetos,
  });

  final List<BusLineInfo> lines;
  final List<BusNetworkStop> stops;
  final List<BusTrajetoInfo> trajetos;
}

String? _cleanText(Object? value) {
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isNotEmpty) return trimmed;
  }
  return null;
}

int compareBusLineNumber(String a, String b) {
  final matchA = RegExp(r'^(\d+)(.*)$').firstMatch(a.trim());
  final matchB = RegExp(r'^(\d+)(.*)$').firstMatch(b.trim());
  if (matchA != null && matchB != null) {
    final numA = int.tryParse(matchA.group(1)!) ?? 0;
    final numB = int.tryParse(matchB.group(1)!) ?? 0;
    if (numA != numB) return numA.compareTo(numB);
    return matchA.group(2)!.toLowerCase().compareTo(matchB.group(2)!.toLowerCase());
  }
  return a.toLowerCase().compareTo(b.toLowerCase());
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
    stops.add(BusStop(
      id: '${item['id'] ?? '${lat}_$lon'}',
      lat: lat.toDouble(),
      lng: lon.toDouble(),
      name: _cleanText(tags['name']),
      shelter: tags['shelter'] == 'yes',
      bench: tags['bench'] == 'yes',
    ));
  }
  return stops;
}

/// Converte `/api/veiculos` do Ponto.OS em lista normalizada de ônibus ao vivo.
List<LiveBus> parseLiveBuses(Map<String, dynamic> json) {
  final rawList = json['data'];
  if (rawList is! List) return const [];

  final buses = <LiveBus>[];
  for (final entry in rawList) {
    if (entry is! Map) continue;
    final gps = entry['gps'] is Map ? entry['gps'] as Map : const <dynamic, dynamic>{};
    double? lat = gps['latitude'] is num ? (gps['latitude'] as num).toDouble() : null;
    double? lng = gps['longitude'] is num ? (gps['longitude'] as num).toDouble() : null;
    if (lat == null || lng == null) {
      final coords = gps['coordinates'];
      if (coords is List && coords.length >= 2 && coords[0] is num && coords[1] is num) {
        lng = (coords[0] as num).toDouble();
        lat = (coords[1] as num).toDouble();
      }
    }
    if (lat == null || lng == null || !lat.isFinite || !lng.isFinite || (lat == 0 && lng == 0)) {
      continue;
    }

    final sinotico = entry['sinotico'] is Map ? entry['sinotico'] as Map : const <dynamic, dynamic>{};
    final numeroLinha = _cleanText(sinotico['numeroLinha']) ?? 'Ônibus';
    final idLinha = _cleanText(sinotico['idLinha']) ?? numeroLinha;
    final prefixo =
        _cleanText(entry['prefixoVeiculo']) ?? _cleanText(entry['numOrdem']) ?? _cleanText(entry['id']) ?? '—';
    final speedRaw = entry['velocidadeAtual'] is num ? (entry['velocidadeAtual'] as num).toDouble() : 0.0;
    final headingRaw = entry['orientacaoInt'] is num ? (entry['orientacaoInt'] as num).toDouble() : 0.0;
    final pctRaw = sinotico['percentTrajeto'] is num ? (sinotico['percentTrajeto'] as num).round().clamp(0, 100) : null;

    buses.add(LiveBus(
      id: _cleanText(entry['id']) ?? '${idLinha}_$prefixo',
      prefixo: prefixo,
      placa: _cleanText(entry['placaVeiculo']),
      lat: lat,
      lng: lng,
      speedKmh: speedRaw.isFinite ? speedRaw.round().clamp(0, 200) : 0,
      heading: headingRaw.isFinite ? headingRaw.round() : 0,
      updatedAt: _cleanText(entry['dataTransmissao']),
      empresa: _cleanText(entry['nomeEmpresa']),
      pontoMaisProximo: _cleanText(sinotico['pontoMaisProximo']) ?? _cleanText(entry['pontoMaisProximo']),
      idLinha: idLinha,
      numeroLinha: numeroLinha,
      nomeLinha: _cleanText(sinotico['nomeLinha']) ?? 'Linha $numeroLinha',
      idTrajeto: _cleanText(sinotico['idTrajeto']) ?? '',
      nomeTrajeto: _cleanText(sinotico['nomeTrajeto']) ?? _cleanText(sinotico['pontoInteresseFinal']),
      sentido: _cleanText(sinotico['sentidoTrajeto']),
      percentTrajeto: pctRaw,
      partidaProgramada: _cleanText(sinotico['partidaProgramada']),
      previsaoChegada: _cleanText(sinotico['previsaoChegada']),
    ));
  }

  buses.sort((a, b) {
    final cmpLine = compareBusLineNumber(a.numeroLinha, b.numeroLinha);
    return cmpLine != 0 ? cmpLine : compareBusLineNumber(a.prefixo, b.prefixo);
  });
  return buses;
}

/// Decodifica polyline padrão Google Encoded Polyline (precisão 1e-5).
List<LatLng> decodePolyline(String encoded) {
  if (encoded.isEmpty) return const [];
  final points = <LatLng>[];
  var index = 0;
  var lat = 0;
  var lng = 0;

  while (index < encoded.length) {
    var shift = 0;
    var result = 0;
    var byte = 0;
    do {
      if (index >= encoded.length) return points;
      byte = encoded.codeUnitAt(index++) - 63;
      result |= (byte & 0x1f) << shift;
      shift += 5;
    } while (byte >= 0x20);
    lat += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);

    shift = 0;
    result = 0;
    do {
      if (index >= encoded.length) return points;
      byte = encoded.codeUnitAt(index++) - 63;
      result |= (byte & 0x1f) << shift;
      shift += 5;
    } while (byte >= 0x20);
    lng += (result & 1) != 0 ? ~(result >> 1) : (result >> 1);

    points.add(LatLng(lat / 1e5, lng / 1e5));
  }
  return points;
}

/// Converte minutos desde 00:00 (ex.: 290, 1450) em HH:MM.
String formatMinutesToHHMM(int mins) {
  final norm = ((mins % 1440) + 1440) % 1440;
  final hh = (norm ~/ 60).toString().padLeft(2, '0');
  final mm = (norm % 60).toString().padLeft(2, '0');
  return '$hh:$mm';
}

List<int> _parseMinutes(Object? value) {
  if (value is! List) return const [];
  return [for (final item in value) if (item is num) item.toInt()];
}

/// Converte `/data/rede.json` com linhas, pontos, rotas e horários.
BusNetwork? parseBusNetwork(Map<String, dynamic> json) {
  final rawLines = json['lines'];
  final rawStops = json['stops'];
  final rawTrajetos = json['trajetos'];
  if (rawLines is! List || rawStops is! List || rawTrajetos is! List) return null;

  final lines = <BusLineInfo>[];
  for (var i = 0; i < rawLines.length; i++) {
    final row = rawLines[i];
    final arr = row is List ? row : const [];
    final id = arr.isNotEmpty ? (_cleanText(arr[0]) ?? '$i') : '$i';
    final numero = arr.length > 1 ? (_cleanText(arr[1]) ?? '$i') : '$i';
    final nome = arr.length > 2 ? (_cleanText(arr[2]) ?? 'Linha $numero') : 'Linha $numero';
    lines.add(BusLineInfo(id: id, numero: numero, nome: nome));
  }

  final stops = <BusNetworkStop>[];
  for (var i = 0; i < rawStops.length; i++) {
    final row = rawStops[i];
    final arr = row is List ? row : const [];
    final lat = arr.length > 2 && arr[2] is num ? (arr[2] as num).toDouble() : double.nan;
    final lng = arr.length > 3 && arr[3] is num ? (arr[3] as num).toDouble() : double.nan;
    stops.add(BusNetworkStop(
      id: arr.isNotEmpty ? (_cleanText(arr[0]) ?? '$i') : '$i',
      nome: arr.length > 1 ? (_cleanText(arr[1]) ?? 'Ponto de ônibus') : 'Ponto de ônibus',
      lat: lat,
      lng: lng,
      endereco: arr.length > 4 ? _cleanText(arr[4]) : null,
    ));
  }

  final trajetos = <BusTrajetoInfo>[];
  for (final item in rawTrajetos) {
    if (item is! Map) continue;
    final lineIndex = item['l'] is num ? (item['l'] as num).toInt() : -1;
    if (lineIndex < 0 || lineIndex >= lines.length) continue;
    final line = lines[lineIndex];
    final h = item['h'] is Map ? item['h'] as Map : const <dynamic, dynamic>{};
    final rawP = item['p'];
    final stopIndices = rawP is List
        ? [
            for (final idx in rawP)
              if (idx is num && idx.toInt() >= 0 && idx.toInt() < stops.length) idx.toInt(),
          ]
        : const <int>[];

    trajetos.add(BusTrajetoInfo(
      id: _cleanText(item['id']) ?? '${line.id}_${trajetos.length}',
      lineIndex: lineIndex,
      idLinha: line.id,
      numeroLinha: line.numero,
      nomeLinha: line.nome,
      sentido: _cleanText(item['s']) ?? 'unico',
      headsign: _cleanText(item['headsign']),
      empresa: _cleanText(item['ag']),
      km: item['km'] is num ? (item['km'] as num).toDouble() : null,
      min: item['min'] is num ? (item['min'] as num).round() : null,
      stopIndices: stopIndices,
      poly: item['poly'] is String ? item['poly'] as String : '',
      horariosUteis: _parseMinutes(h['u']),
      horariosSabado: _parseMinutes(h['s']),
      horariosDomingo: _parseMinutes(h['d']),
    ));
  }

  return BusNetwork(lines: lines, stops: stops, trajetos: trajetos);
}

/// Serviço para frota ao vivo, linhas, rotas e horários (Ponto.OS) + paradas OSM.
class BusStopsService {
  BusStopsService({http.Client? client}) : _client = client ?? http.Client();

  static final BusStopsService instance = BusStopsService();

  final http.Client _client;
  final Map<String, List<BusStop>> _cache = {};
  final Map<String, Future<List<BusStop>>> _inFlight = {};

  BusNetwork? _networkCache;
  Future<BusNetwork?>? _networkInFlight;

  Future<List<LiveBus>> fetchLiveBuses({String subs = '*:*:*'}) async {
    try {
      final uri = Uri.parse(kPontoOsVehiclesUrl).replace(queryParameters: {'subs': subs});
      final res = await _client.get(uri, headers: {
        'Accept': 'application/json',
        'User-Agent': 'FamiliaEmCasa/1.2 (mobile)',
      }).timeout(const Duration(seconds: 10));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) {
          return parseLiveBuses(decoded);
        }
      }
    } catch (_) {}
    return const [];
  }

  Future<BusNetwork?> fetchNetwork() {
    if (_networkCache != null) return Future.value(_networkCache);
    if (_networkInFlight != null) return _networkInFlight!;

    final future = _fetchNetworkInternal().whenComplete(() {
      _networkInFlight = null;
    });
    _networkInFlight = future;
    return future;
  }

  Future<BusNetwork?> _fetchNetworkInternal() async {
    try {
      final res = await _client.get(Uri.parse(kPontoOsRedeUrl), headers: {
        'Accept': 'application/json',
        'User-Agent': 'FamiliaEmCasa/1.2 (mobile)',
      }).timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic>) {
          final parsed = parseBusNetwork(decoded);
          if (parsed != null) _networkCache = parsed;
          return parsed;
        }
      }
    } catch (_) {}
    return null;
  }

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
