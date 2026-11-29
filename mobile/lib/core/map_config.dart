/// Chave do TomTom, injetada na compilação (nunca escrita no código):
///   flutter run --dart-define-from-file=dart_defines.json
/// (copie dart_defines.example.json para dart_defines.json, que o git ignora).
const String kTomTomKey = String.fromEnvironment('TOMTOM_KEY');

/// Tiles de 512 px: cobrem 4x a área de um tile de 256 px, então a mesma tela
/// gasta menos pedidos da franquia gratuita. Se o mapa aparecer desalinhado,
/// troque por 256 e zoomOffset 0.
const int kTileSize = 512;

String get tomtomTileUrl =>
    'https://api.tomtom.com/map/1/tile/basic/main/{z}/{x}/{y}.png?key=$kTomTomKey&tileSize=$kTileSize';
