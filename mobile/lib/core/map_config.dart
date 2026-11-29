/// Chave do TomTom, injetada na compilação (usada na geocodificação reversa):
///   flutter run --dart-define-from-file=dart_defines.json
const String kTomTomKey = String.fromEnvironment('TOMTOM_KEY');

enum MapLayerMode { ruas, onibus }

/// Tiles de ruas nítidas em português (256 px, sem depender de chave).
const String kStreetsTileUrl = 'https://a.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png';

/// Tiles de transporte público (linhas de ônibus, terminais e paradas).
const String kBusTileUrl = 'https://tile.memomaps.de/tilegen/{z}/{x}/{y}.png';

/// Tamanho nativo de tile (256 px mantém rótulos de ruas grandes e nítidos).
const int kTileSize = 256;

String get tomtomTileUrl =>
    'https://api.tomtom.com/map/1/tile/basic/main/{z}/{x}/{y}.png?key=$kTomTomKey&tileSize=$kTileSize';
