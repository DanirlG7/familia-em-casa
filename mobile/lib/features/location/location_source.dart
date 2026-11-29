import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:geolocator/geolocator.dart';

import '../../core/firebase_config.dart' show kUseEmulator;

/// Por padrão, no emulador as posições são FICTÍCIAS. Para usar o GPS real:
/// --dart-define=FAKE_LOCATION=false
const bool kFakeLocation = bool.fromEnvironment('FAKE_LOCATION', defaultValue: kUseEmulator);

class LocationFix {
  const LocationFix({required this.lat, required this.lng, required this.acc});
  final double lat;
  final double lng;
  final double acc;
}

class LocationFailure implements Exception {
  const LocationFailure(this.message, {this.canOpenSettings = false});
  final String message;
  final bool canOpenSettings;
  @override
  String toString() => message;
}

abstract class LocationSource {
  bool get isFake;

  /// Verifica GPS e permissões; lança [LocationFailure] se não der.
  /// Com [interactive] falso (ex.: ao abrir o app), nunca abre o pedido de permissão.
  Future<void> prepare({bool interactive = true});

  /// Fluxo de posições. Cancelar a assinatura para de usar o GPS.
  Stream<LocationFix> positions();
}

LocationSource createLocationSource({double dLat = 0, double dLng = 0}) =>
    kFakeLocation ? FakeLocationSource(dLat: dLat, dLng: dLng) : GeolocatorSource();

/// Percorre uma rota fictícia em Cuiabá, em círculo. Nunca toca o GPS.
class FakeLocationSource implements LocationSource {
  FakeLocationSource({
    this.interval = const Duration(seconds: 3),
    this.dLat = 0,
    this.dLng = 0,
  });

  final Duration interval;
  final double dLat;
  final double dLng;

  static const _rota = <List<double>>[
    [-15.5961, -56.0967],
    [-15.5990, -56.0940],
    [-15.6020, -56.0915],
    [-15.6050, -56.0900], // "casa" do seed
    [-15.6030, -56.0960],
  ];
  static const _passosPorTrecho = 10;

  @override
  bool get isFake => true;

  @override
  Future<void> prepare({bool interactive = true}) async {}

  LocationFix at(int i) {
    final total = _rota.length * _passosPorTrecho;
    final idx = i % total;
    final seg = idx ~/ _passosPorTrecho;
    final t = (idx % _passosPorTrecho) / _passosPorTrecho;
    final a = _rota[seg];
    final b = _rota[(seg + 1) % _rota.length];
    final rnd = math.Random(i);
    return LocationFix(
      lat: a[0] + (b[0] - a[0]) * t + dLat,
      lng: a[1] + (b[1] - a[1]) * t + dLng,
      acc: 5 + rnd.nextDouble() * 10,
    );
  }

  @override
  Stream<LocationFix> positions() async* {
    var i = 0;
    while (true) {
      yield at(i++);
      await Future<void>.delayed(interval);
    }
  }
}

/// GPS real via Android Location Services / Apple Core Location (pacote geolocator).
class GeolocatorSource implements LocationSource {
  @override
  bool get isFake => false;

  @override
  Future<void> prepare({bool interactive = true}) async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationFailure('O GPS está desligado. Ative a localização do celular.');
    }
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied && interactive) p = await Geolocator.requestPermission();
    if (p == LocationPermission.denied) {
      throw const LocationFailure('Permissão de localização negada. Sem ela não dá para compartilhar.');
    }
    if (p == LocationPermission.deniedForever) {
      throw const LocationFailure(
        'A permissão de localização está bloqueada. Libere nas configurações do app.',
        canOpenSettings: true,
      );
    }
  }

  @override
  Stream<LocationFix> positions() {
    final LocationSettings settings;
    if (Platform.isAndroid) {
      settings = AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 20,
        intervalDuration: const Duration(seconds: 10),
        // Serviço em primeiro plano: mantém a localização com a tela apagada
        // e mostra uma notificação visível enquanto o compartilhamento está ativo.
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'Família em Casa',
          notificationText: 'Compartilhando sua localização com quem você autorizou.',
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    } else if (Platform.isIOS) {
      settings = AppleSettings(
        accuracy: LocationAccuracy.high,
        activityType: ActivityType.automotiveNavigation,
        distanceFilter: 20,
        pauseLocationUpdatesAutomatically: true,
        showBackgroundLocationIndicator: true,
        allowBackgroundLocationUpdates: true,
      );
    } else {
      settings = const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 20);
    }
    return Geolocator.getPositionStream(locationSettings: settings).map(
      (p) => LocationFix(lat: p.latitude, lng: p.longitude, acc: p.accuracy),
    );
  }

  static Future<void> abrirConfiguracoes() => Geolocator.openAppSettings();
}
