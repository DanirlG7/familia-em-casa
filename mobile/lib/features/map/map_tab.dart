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
  Timer? _busPollTimer;

  MapLayerMode _layer = MapLayerMode.gps;
  String? _activeBusLineId;
  String _activeBusLineLabel = '';
  List<List<LatLng>> _routePolylines = const [];
  List<BusNetworkStop> _routeStops = const [];
  List<LiveBus> _liveBuses = const [];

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
    _busPollTimer?.cancel();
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

  void _clearBusRoute() {
    _busPollTimer?.cancel();
    _busPollTimer = null;
    setState(() {
      _activeBusLineId = null;
      _activeBusLineLabel = '';
      _routePolylines = const [];
      _routeStops = const [];
      _liveBuses = const [];
    });
  }

  Future<void> _activateBusRoute(BusMapSelection sel) async {
    _busPollTimer?.cancel();
    setState(() {
      _activeBusLineId = sel.lineId;
      _activeBusLineLabel = 'Linha';
      _routePolylines = const [];
      _routeStops = const [];
      _liveBuses = const [];
    });

    final hasCenter = sel.lat != null && sel.lng != null;
    if (hasCenter && _ready) {
      _map.move(LatLng(sel.lat!, sel.lng!), 15.5);
    }

    final net = await BusStopsService.instance.fetchNetwork();
    if (!mounted || _activeBusLineId != sel.lineId) return;
    if (net != null) {
      final line = net.lines.where((l) => l.id == sel.lineId || l.numero == sel.lineId).firstOrNull;
      final trajetos = net.trajetos.where((t) => t.idLinha == sel.lineId || t.numeroLinha == sel.lineId).toList();
      final polys = <List<LatLng>>[];
      final seenStopIds = <String>{};
      final stops = <BusNetworkStop>[];
      final allBounds = <LatLng>[];

      for (final t in trajetos) {
        final decoded = decodePolyline(t.poly);
        if (decoded.length >= 2) {
          polys.add(decoded);
          allBounds.addAll(decoded);
        }
        for (final idx in t.stopIndices) {
          final st = net.stops[idx];
          if (st.lat.isFinite && st.lng.isFinite && seenStopIds.add(st.id)) {
            stops.add(st);
          }
        }
      }

      setState(() {
        _activeBusLineLabel = line != null ? '${line.numero} · ${line.nome}' : sel.lineId;
        _routePolylines = polys;
        _routeStops = stops;
      });

      if (!hasCenter && allBounds.length >= 2 && _ready) {
        _map.fitCamera(CameraFit.coordinates(
          coordinates: allBounds,
          padding: const EdgeInsets.fromLTRB(50, 80, 50, 170),
          maxZoom: 15,
        ));
      }
    }

    Future<void> refreshBuses() async {
      final all = await BusStopsService.instance.fetchLiveBuses();
      if (!mounted || _activeBusLineId != sel.lineId) return;
      final matching = all.where((b) => b.idLinha == sel.lineId || b.numeroLinha == sel.lineId).toList();
      setState(() {
        _liveBuses = matching;
        if (_activeBusLineLabel == 'Linha' && matching.isNotEmpty) {
          _activeBusLineLabel = '${matching.first.numeroLinha} · ${matching.first.nomeLinha}';
        }
      });
    }

    await refreshBuses();
    _busPollTimer = Timer.periodic(const Duration(seconds: 10), (_) => refreshBuses());
  }

  Future<void> _openBusLive({
    BusLivePanel panel = BusLivePanel.frota,
    String? lineId,
    String? contextLabel,
  }) async {
    final result = await Navigator.of(context).push<BusMapSelection>(
      MaterialPageRoute<BusMapSelection>(
        fullscreenDialog: true,
        builder: (_) => BusLiveScreen(
          initialPanel: panel,
          initialLineId: lineId ?? _activeBusLineId,
          contextLabel: contextLabel,
        ),
      ),
    );
    if (result != null && mounted) {
      await _activateBusRoute(result);
    }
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

  void _detalhesBus(LiveBus bus) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('🚌 Linha ${bus.numeroLinha} — ${bus.nomeLinha}', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            if (bus.nomeTrajeto != null) Text('Sentido: ${bus.nomeTrajeto}'),
            Text('Veículo ${bus.prefixo}${bus.placa != null ? ' · ${bus.placa}' : ''} · ${bus.speedKmh} km/h'),
            if (bus.pontoMaisProximo != null) Text('📍 Próximo ponto: ${bus.pontoMaisProximo}'),
            if (bus.partidaProgramada != null || bus.previsaoChegada != null)
              Text(
                '⏱️ ${bus.partidaProgramada != null ? 'Saída ${bus.partidaProgramada}' : ''}'
                '${bus.previsaoChegada != null ? ' · Previsão ${bus.previsaoChegada}' : ''}',
              ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(context);
                _openBusLive(
                  panel: BusLivePanel.pontos,
                  lineId: bus.idLinha,
                  contextLabel: 'Linha ${bus.numeroLinha}',
                );
              },
              icon: const Icon(Icons.schedule),
              label: const Text('Ver horários da linha'),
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
                maxZoom: _layer == MapLayerMode.gps ? 20 : 19,
                onMapReady: () {
                  _ready = true;
                  _maybeFit();
                },
              ),
              children: [
                ...mapTileLayers(_layer),
                if (_routePolylines.isNotEmpty)
                  PolylineLayer(polylines: [
                    for (var i = 0; i < _routePolylines.length; i++)
                      Polyline(
                        points: _routePolylines[i],
                        strokeWidth: 4.5,
                        color: i == 0 ? const Color(0xFF187D63) : const Color(0xFF3949AB),
                      ),
                  ]),
                if (_routeStops.isNotEmpty)
                  MarkerLayer(markers: [
                    for (final s in _routeStops)
                      Marker(
                        point: LatLng(s.lat, s.lng),
                        width: 10,
                        height: 10,
                        child: Tooltip(
                          message: s.nome,
                          child: Container(
                            decoration: BoxDecoration(
                              color: Colors.indigo.shade700,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 1.5),
                            ),
                          ),
                        ),
                      ),
                  ]),
                if (_liveBuses.isNotEmpty)
                  MarkerLayer(markers: [
                    for (final bus in _liveBuses)
                      Marker(
                        point: LatLng(bus.lat, bus.lng),
                        width: 78,
                        height: 28,
                        child: GestureDetector(
                          onTap: () => _detalhesBus(bus),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: const Color(0xFF283593),
                              borderRadius: BorderRadius.circular(99),
                              border: Border.all(color: Colors.white, width: 2),
                              boxShadow: const [BoxShadow(blurRadius: 5, color: Colors.black38)],
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Icons.directions_bus, color: Colors.white, size: 13),
                                const SizedBox(width: 3),
                                Text(
                                  bus.numeroLinha,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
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
                        label: 'GPS',
                        icon: Icons.my_location,
                        selected: _layer == MapLayerMode.gps,
                        onTap: () => setState(() => _layer = MapLayerMode.gps),
                      ),
                      const SizedBox(width: 4),
                      _LayerButton(
                        label: 'Ruas',
                        icon: Icons.map_outlined,
                        selected: _layer == MapLayerMode.ruas,
                        onTap: () => setState(() => _layer = MapLayerMode.ruas),
                      ),
                      const SizedBox(width: 4),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        ),
                        onPressed: () => _openBusLive(panel: BusLivePanel.frota),
                        icon: const Icon(Icons.directions_bus_outlined, size: 16),
                        label: const Text('Ao vivo', style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_activeBusLineId != null)
              Positioned(
                top: 60,
                left: 12,
                right: 12,
                child: Center(
                  child: Material(
                    elevation: 3,
                    borderRadius: BorderRadius.circular(20),
                    color: Theme.of(context).colorScheme.surface.withOpacity(0.96),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 4, 6, 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              '🚌 $_activeBusLineLabel (${_liveBuses.length} ao vivo)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                            ),
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                            ),
                            onPressed: _clearBusRoute,
                            child: const Text('✕ Limpar', style: TextStyle(fontSize: 11)),
                          ),
                        ],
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
