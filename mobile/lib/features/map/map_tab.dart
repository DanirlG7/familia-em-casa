import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/map_config.dart';
import 'base_layers.dart';
import 'bus_live_screen.dart';
import 'bus_stops_service.dart';
import 'freshness.dart';
import 'geocoding_service.dart';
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

  MapLayerMode _layer = MapLayerMode.ruas;
  List<BusStop> _busStops = const [];
  Timer? _stopsDebounce;
  bool _zoomHint = false;

  String? _selectedUid;
  final Map<String, String> _addresses = {};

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
    _stopsDebounce?.cancel();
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

  void _scheduleLoadStops(LatLng center, double zoom, {bool immediate = false}) {
    _stopsDebounce?.cancel();
    if (_layer != MapLayerMode.onibus) {
      if (_busStops.isNotEmpty || _zoomHint) {
        setState(() {
          _busStops = const [];
          _zoomHint = false;
        });
      }
      return;
    }

    if (zoom < 14) {
      if (_busStops.isNotEmpty || !_zoomHint) {
        setState(() {
          _busStops = const [];
          _zoomHint = true;
        });
      }
      return;
    }

    if (_zoomHint) {
      setState(() => _zoomHint = false);
    }

    void run() {
      BusStopsService.instance.fetchNearby(center.latitude, center.longitude).then((stops) {
        if (!mounted || _layer != MapLayerMode.onibus) return;
        setState(() => _busStops = stops);
      });
    }

    if (immediate) {
      run();
    } else {
      _stopsDebounce = Timer(const Duration(milliseconds: 500), run);
    }
  }

  void _setLayer(MapLayerMode next) {
    if (_layer == next) return;
    setState(() => _layer = next);
    if (next == MapLayerMode.onibus && _ready) {
      _scheduleLoadStops(_map.camera.center, _map.camera.zoom, immediate: true);
    } else {
      _stopsDebounce?.cancel();
      setState(() {
        _busStops = const [];
        _zoomHint = false;
      });
    }
  }

  void _openBusLive({BusLivePanel panel = BusLivePanel.frota, String? contextLabel}) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => BusLiveScreen(initialPanel: panel, contextLabel: contextLabel),
      ),
    );
  }

  Future<void> _selectPerson(Person p) async {
    if (!p.hasLocation) return;
    _map.move(LatLng(p.lat!, p.lng!), 16);
    setState(() => _selectedUid = p.uid);
    final addr = await GeocodingService.instance.lookup(p.lat!, p.lng!);
    if (mounted && addr != null) {
      setState(() => _addresses[p.uid] = addr);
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
    final nome = p.isMe ? 'Eu' : p.nome;
    final addrFuture = GeocodingService.instance.lookup(p.lat!, p.lng!);
    final inTransit = p.speedKmh != null && p.speedKmh! >= 12;

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(nome, style: Theme.of(context).textTheme.titleLarge)),
                if (inTransit)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE8EAF6),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      '🚌 Em deslocamento (~${p.speedKmh!.round()} km/h)',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF283593),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            FutureBuilder<String?>(
              future: addrFuture,
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Text('📍 Buscando rua...', style: TextStyle(color: Colors.black54));
                }
                final addr = snap.data;
                if (addr == null) {
                  return const Text('📍 Endereço aproximado indisponível', style: TextStyle(color: Colors.black54));
                }
                return Text('📍 $addr', style: const TextStyle(fontWeight: FontWeight.w500));
              },
            ),
            const SizedBox(height: 6),
            Text('Atualizado às ${_hora(p.tsMs!)} (${_rel(p)})'),
            if (p.acc != null) Text('Precisão aproximada: ${p.acc!.round()} m'),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    _selectPerson(p);
                  },
                  icon: const Icon(Icons.center_focus_strong),
                  label: const Text('Centralizar'),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    _openBusLive(panel: BusLivePanel.frota, contextLabel: nome);
                  },
                  icon: const Icon(Icons.directions_bus),
                  label: const Text('Ônibus ao vivo'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _detalhesPonto(BusStop stop) {
    final title = stop.name ?? 'Ponto de ônibus';
    final detalhes = <String>[
      if (stop.shelter) 'Com abrigo',
      if (stop.bench) 'Com banco',
    ];

    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('🚏 $title', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(detalhes.isEmpty ? 'Parada de transporte público' : detalhes.join(' · ')),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(context);
                _openBusLive(panel: BusLivePanel.pontos, contextLabel: title);
              },
              icon: const Icon(Icons.directions_bus),
              label: const Text('Ver linhas e horários ao vivo'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _marcador(Person p) {
    final cor = _cor(p);
    final inicial = (p.isMe ? 'Eu' : p.nome).characters.first.toUpperCase();
    final inTransit = p.speedKmh != null && p.speedKmh! >= 12;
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
                child: Text(
                  '${inTransit ? '🚌 ' : ''}${p.isMe ? 'Eu' : p.nome} · ${_rel(p)}',
                  style: const TextStyle(fontSize: 11),
                ),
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
        final selectedPerson = _selectedUid == null
            ? null
            : pessoas.where((p) => p.uid == _selectedUid).firstOrNull;
        final selectedAddr = selectedPerson == null ? null : _addresses[selectedPerson.uid];

        return Stack(
          children: [
            FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: const LatLng(-15.601, -56.097),
                initialZoom: 15,
                maxZoom: _layer == MapLayerMode.ruas ? 19 : 18,
                onMapReady: () {
                  _ready = true;
                  _maybeFit();
                },
                onPositionChanged: (pos, _) {
                  if (_layer == MapLayerMode.onibus) {
                    _scheduleLoadStops(pos.center, pos.zoom);
                  }
                },
              ),
              children: [
                ...mapTileLayers(_layer),
                if (_layer == MapLayerMode.onibus && _busStops.isNotEmpty)
                  MarkerLayer(markers: [
                    for (final stop in _busStops)
                      Marker(
                        point: LatLng(stop.lat, stop.lng),
                        width: 26,
                        height: 26,
                        child: GestureDetector(
                          onTap: () => _detalhesPonto(stop),
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.indigo.shade600,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                              boxShadow: const [BoxShadow(blurRadius: 3, color: Colors.black26)],
                            ),
                            child: const Icon(
                              Icons.directions_bus_rounded,
                              color: Colors.white,
                              size: 14,
                            ),
                          ),
                        ),
                      ),
                  ]),
                MarkerLayer(markers: [
                  for (final p in comPosicao)
                    Marker(
                      point: LatLng(p.lat!, p.lng!),
                      width: 150,
                      height: 40,
                      child: _marcador(p),
                    ),
                ]),
                ...mapAttribution(_layer),
              ],
            ),
            Positioned(
              top: 10,
              right: 10,
              child: Material(
                elevation: 3,
                borderRadius: BorderRadius.circular(24),
                color: Theme.of(context).colorScheme.surface.withOpacity(0.96),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _LayerButton(
                        label: 'Ruas',
                        icon: Icons.map_outlined,
                        selected: _layer == MapLayerMode.ruas,
                        onTap: () => _setLayer(MapLayerMode.ruas),
                      ),
                      const SizedBox(width: 4),
                      _LayerButton(
                        label: 'Ônibus',
                        icon: Icons.directions_bus_outlined,
                        selected: _layer == MapLayerMode.onibus,
                        onTap: () => _setLayer(MapLayerMode.onibus),
                      ),
                      const SizedBox(width: 4),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        ),
                        onPressed: () => _openBusLive(
                          panel: _layer == MapLayerMode.onibus ? BusLivePanel.linhas : BusLivePanel.frota,
                        ),
                        icon: const Icon(Icons.schedule, size: 16),
                        label: const Text('Ao vivo', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_zoomHint && _layer == MapLayerMode.onibus)
              Positioned(
                top: 62,
                left: 16,
                right: 16,
                child: Center(
                  child: Material(
                    elevation: 2,
                    borderRadius: BorderRadius.circular(20),
                    color: Theme.of(context).colorScheme.surface.withOpacity(0.95),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      child: Text(
                        'Aproxime o zoom para ver pontos 🚏',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
                      ),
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
                      if (selectedPerson != null && selectedAddr != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            '📍 ${selectedPerson.isMe ? 'Eu' : selectedPerson.nome}: $selectedAddr',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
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
                                      ? '${(p.speedKmh != null && p.speedKmh! >= 12) ? '🚌 ' : ''}${p.isMe ? 'Eu' : p.nome} · ${_rel(p)}'
                                      : '${p.isMe ? 'Eu' : p.nome} · sem posição'),
                                  onPressed: p.hasLocation ? () => _selectPerson(p) : null,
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

class _LayerButton extends StatelessWidget {
  const _LayerButton({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? cs.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: selected ? cs.onPrimary : cs.onSurfaceVariant),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: selected ? cs.onPrimary : cs.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
