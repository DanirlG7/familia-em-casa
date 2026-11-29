import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/map_config.dart';
import 'freshness.dart';
import 'map_people_controller.dart';

String _hora(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  String p(int n) => n.toString().padLeft(2, '0');
  return '${p(d.hour)}:${p(d.minute)}:${p(d.second)}';
}

class MapTab extends StatefulWidget {
  const MapTab({super.key, required this.controller});
  final MapPeopleController controller;

  @override
  State<MapTab> createState() => _MapTabState();
}

class _MapTabState extends State<MapTab> with AutomaticKeepAliveClientMixin {
  final _map = MapController();
  bool _ready = false;
  bool _fitted = false;
  Timer? _tick;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_maybeFit);
    // Atualiza os "há X min" sem depender de novas posições.
    _tick = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_maybeFit);
    _tick?.cancel();
    _map.dispose();
    super.dispose();
  }

  List<LatLng> _pontos() => [
        for (final p in widget.controller.sorted)
          if (p.hasLocation) LatLng(p.lat!, p.lng!),
      ];

  void _maybeFit() {
    if (!_ready || _fitted) return;
    final pts = _pontos();
    if (pts.isEmpty) return;
    _fitted = true;
    _verTodos();
  }

  void _verTodos() {
    final pts = _pontos();
    if (pts.isEmpty) return;
    if (pts.length == 1) {
      _map.move(pts.first, 15);
    } else {
      _map.fitCamera(CameraFit.coordinates(
        coordinates: pts,
        padding: const EdgeInsets.fromLTRB(60, 80, 60, 170),
        maxZoom: 16,
      ));
    }
  }

  Color _cor(Person p) {
    if (p.isMe) return Colors.blue;
    final age = widget.controller.serverNowMs - p.tsMs!;
    return switch (nivel(age)) {
      Freshness.recente => Colors.green,
      Freshness.atrasada => Colors.orange,
      Freshness.antiga => Colors.grey,
    };
  }

  String _rel(Person p) => relativo(widget.controller.serverNowMs - p.tsMs!);

  void _detalhes(Person p) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(p.isMe ? 'Eu' : p.nome, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text('Atualizado às ${_hora(p.tsMs!)} (${_rel(p)})'),
            if (p.acc != null) Text('Precisão aproximada: ${p.acc!.round()} m'),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(context);
                _map.move(LatLng(p.lat!, p.lng!), 16);
              },
              icon: const Icon(Icons.center_focus_strong),
              label: const Text('Centralizar'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _marcador(Person p) {
    final cor = _cor(p);
    final inicial = (p.isMe ? 'Eu' : p.nome).characters.first.toUpperCase();
    return GestureDetector(
      onTap: () => _detalhes(p),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Container(
            decoration: BoxDecoration(
              color: cor,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 3),
              boxShadow: const [BoxShadow(blurRadius: 4, color: Colors.black38)],
            ),
            alignment: Alignment.center,
            child: Text(inicial, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
          Positioned(
            top: 42,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surface.withOpacity(0.92),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text('${p.isMe ? 'Eu' : p.nome} · ${_rel(p)}', style: const TextStyle(fontSize: 11)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final pessoas = widget.controller.sorted;
        final comPosicao = pessoas.where((p) => p.hasLocation).toList();
        return Stack(
          children: [
            FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: const LatLng(-15.601, -56.097),
                initialZoom: 13,
                maxZoom: 18,
                onMapReady: () {
                  _ready = true;
                  _maybeFit();
                },
              ),
              children: [
                if (kTomTomKey.isNotEmpty)
                  TileLayer(
                    urlTemplate: tomtomTileUrl,
                    userAgentPackageName: 'br.com.familia.familia_localizacao',
                    tileSize: kTileSize.toDouble(),
                    zoomOffset: kTileSize == 512 ? -1 : 0,
                  ),
                MarkerLayer(markers: [
                  for (final p in comPosicao)
                    Marker(
                      point: LatLng(p.lat!, p.lng!),
                      width: 140,
                      height: 40,
                      child: _marcador(p),
                    ),
                ]),
                if (kTomTomKey.isNotEmpty)
                  const RichAttributionWidget(
                    alignment: AttributionAlignment.bottomLeft,
                    showFlutterMapAttribution: false,
                    attributions: [TextSourceAttribution('© TomTom')],
                  ),
              ],
            ),
            if (kTomTomKey.isEmpty)
              Positioned(
                top: 8,
                left: 8,
                right: 8,
                child: Card(
                  color: Theme.of(context).colorScheme.tertiaryContainer,
                  child: const Padding(
                    padding: EdgeInsets.all(10),
                    child: Text(
                      'Mapa sem chave do TomTom: mostrando só os marcadores. '
                      'Rode com --dart-define-from-file=dart_defines.json.',
                    ),
                  ),
                ),
              ),
            Positioned(
              left: 8,
              right: 8,
              bottom: 8,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(children: [
                        Expanded(child: Text('Pessoas', style: Theme.of(context).textTheme.titleSmall)),
                        TextButton.icon(
                          onPressed: comPosicao.isEmpty ? null : _verTodos,
                          icon: const Icon(Icons.fit_screen),
                          label: const Text('Ver todos'),
                        ),
                      ]),
                      if (pessoas.where((p) => !p.isMe).isEmpty)
                        const Text('Ninguém compartilha com você ainda.')
                      else if (comPosicao.where((p) => !p.isMe).isEmpty)
                        const Text('Ninguém está compartilhando com você agora.'),
                      SizedBox(
                        height: 48,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            for (final p in pessoas)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ActionChip(
                                  avatar: CircleAvatar(
                                    radius: 6,
                                    backgroundColor: p.hasLocation ? _cor(p) : Colors.grey.shade400,
                                  ),
                                  label: Text(p.hasLocation
                                      ? '${p.isMe ? 'Eu' : p.nome} · ${_rel(p)}'
                                      : '${p.isMe ? 'Eu' : p.nome} · sem posição'),
                                  onPressed: p.hasLocation
                                      ? () => _map.move(LatLng(p.lat!, p.lng!), 16)
                                      : null,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
