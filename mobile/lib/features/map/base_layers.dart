import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';

import '../../core/map_config.dart';

/// Camada de tiles do TomTom (vazia se não houver chave).
List<Widget> tomtomTile() => [
      if (kTomTomKey.isNotEmpty)
        TileLayer(
          urlTemplate: tomtomTileUrl,
          userAgentPackageName: 'br.com.familia.familia_localizacao',
          tileSize: kTileSize.toDouble(),
          zoomOffset: kTileSize == 512 ? -1 : 0,
        ),
    ];

List<Widget> tomtomAttribution() => [
      if (kTomTomKey.isNotEmpty)
        const RichAttributionWidget(
          alignment: AttributionAlignment.bottomLeft,
          showFlutterMapAttribution: false,
          attributions: [TextSourceAttribution('© TomTom')],
        ),
    ];
