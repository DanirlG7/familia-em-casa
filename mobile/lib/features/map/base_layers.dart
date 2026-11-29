import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../core/map_config.dart';

/// Camada base de tiles com suporte a alternância instantânea entre Ruas e Ônibus.
List<Widget> mapTileLayers(MapLayerMode mode) => [
      TileLayer(
        key: ValueKey(mode),
        urlTemplate: mode == MapLayerMode.onibus ? kBusTileUrl : kStreetsTileUrl,
        userAgentPackageName: 'br.com.familia.familia_localizacao',
        tileSize: kTileSize.toDouble(),
      ),
    ];

List<Widget> mapAttribution(MapLayerMode mode) => [
      RichAttributionWidget(
        alignment: AttributionAlignment.bottomLeft,
        showFlutterMapAttribution: false,
        attributions: [
          TextSourceAttribution(
            mode == MapLayerMode.onibus
                ? '© OpenStreetMap · © ÖPNVKarte'
                : '© OpenStreetMap · © CARTO',
          ),
        ],
      ),
    ];

/// Mantido para compatibilidade com a tela Minha Casa (exibe ruas nítidas sempre).
List<Widget> tomtomTile() => mapTileLayers(MapLayerMode.ruas);

List<Widget> tomtomAttribution() => mapAttribution(MapLayerMode.ruas);
