import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../core/map_config.dart';

bool _usesTomTom(MapLayerMode mode) => mode == MapLayerMode.gps && hasTomTomKey;

/// Camada base de tiles com alternância instantânea entre GPS (TomTom limpo) e Ruas (OSM).
List<Widget> mapTileLayers(MapLayerMode mode) => [
      TileLayer(
        key: ValueKey(mode),
        urlTemplate: _usesTomTom(mode) ? tomtomTileUrl : kStreetsTileUrl,
        userAgentPackageName: 'br.com.familia.familia_localizacao',
        tileSize: kTileSize.toDouble(),
      ),
    ];

List<Widget> mapAttribution(MapLayerMode mode) => [
      RichAttributionWidget(
        alignment: AttributionAlignment.bottomLeft,
        showFlutterMapAttribution: false,
        attributions: [
          TextSourceAttribution(_usesTomTom(mode) ? '© TomTom' : '© OpenStreetMap'),
        ],
      ),
    ];

/// Mantido para compatibilidade com a tela Minha Casa (exibe mapa GPS limpo sempre).
List<Widget> tomtomTile() => mapTileLayers(MapLayerMode.gps);

List<Widget> tomtomAttribution() => mapAttribution(MapLayerMode.gps);
