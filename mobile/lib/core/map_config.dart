/// Chave do TomTom, injetada na compilação (tiles GPS + geocodificação reversa):
///   flutter run --dart-define-from-file=dart_defines.json
const String kTomTomKey = String.fromEnvironment('TOMTOM_KEY');

bool get hasTomTomKey => kTomTomKey.trim().isNotEmpty;

enum MapLayerMode { gps, ruas }

/// Tiles detalhados OpenStreetMap (256 px).
const String kStreetsTileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

/// Tamanho nativo de tile (256 px mantém rótulos legíveis e nítidos).
const int kTileSize = 256;

String get tomtomTileUrl =>
    'https://api.tomtom.com/map/1/tile/basic/main/{z}/{x}/{y}.png?key=${Uri.encodeQueryComponent(kTomTomKey.trim())}&tileSize=$kTileSize';
