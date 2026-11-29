import 'dart:async';

import 'package:flutter/material.dart';

import 'bus_stops_service.dart';

enum BusLivePanel { frota, linhas, pontos }

class BusMapSelection {
  const BusMapSelection({
    required this.lineId,
    this.lat,
    this.lng,
  });

  final String lineId;
  final double? lat;
  final double? lng;
}

/// Tela nativa para consultar frota de ônibus ao vivo, linhas, rotas e horários de Cuiabá/VG
/// e opcionalmente exibir uma linha específica no mapa do aplicativo.
class BusLiveScreen extends StatefulWidget {
  const BusLiveScreen({
    super.key,
    this.initialPanel = BusLivePanel.frota,
    this.initialLineId,
    this.contextLabel,
  });

  final BusLivePanel initialPanel;
  final String? initialLineId;
  final String? contextLabel;

  @override
  State<BusLiveScreen> createState() => _BusLiveScreenState();
}

class _BusLiveScreenState extends State<BusLiveScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _searchCtrl = TextEditingController();
  Timer? _pollTimer;

  List<LiveBus> _buses = const [];
  BusNetwork? _network;
  bool _loadingLive = true;
  bool _loadingNetwork = true;
  String _query = '';
  String _selectedLineId = '';
  String _selectedTrajetoId = '';
  int _dayIndex = 0; // 0 = Úteis, 1 = Sábados, 2 = Domingos

  @override
  void initState() {
    super.initState();
    _tabs = TabController(
      length: 3,
      vsync: this,
      initialIndex: switch (widget.initialPanel) {
        BusLivePanel.frota => 0,
        BusLivePanel.linhas => 1,
        BusLivePanel.pontos => 2,
      },
    );
    _dayIndex = switch (DateTime.now().weekday) {
      DateTime.saturday => 1,
      DateTime.sunday => 2,
      _ => 0,
    };
    if (widget.initialLineId != null && widget.initialLineId!.isNotEmpty) {
      _selectedLineId = widget.initialLineId!;
    }
    _searchCtrl.addListener(() {
      if (mounted) setState(() => _query = _searchCtrl.text.trim().toLowerCase());
    });

    _loadLive();
    _loadNetwork();
    _pollTimer = Timer.periodic(const Duration(seconds: 10), (_) => _loadLive(quiet: true));
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _tabs.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadLive({bool quiet = false}) async {
    if (!quiet && mounted) setState(() => _loadingLive = true);
    final list = await BusStopsService.instance.fetchLiveBuses();
    if (!mounted) return;
    setState(() {
      _buses = list;
      _loadingLive = false;
    });
  }

  Future<void> _loadNetwork() async {
    final net = await BusStopsService.instance.fetchNetwork();
    if (!mounted) return;
    setState(() {
      _network = net;
      _loadingNetwork = false;
      if (_selectedLineId.isEmpty && net != null && net.lines.isNotEmpty) {
        _selectedLineId = net.lines.first.id;
      }
    });
  }

  Map<String, int> _liveCountByLine() {
    final map = <String, int>{};
    for (final b in _buses) {
      map[b.idLinha] = (map[b.idLinha] ?? 0) + 1;
    }
    return map;
  }

  Map<String, LiveBus> _firstBusByLine() {
    final map = <String, LiveBus>{};
    for (final b in _buses) {
      map.putIfAbsent(b.idLinha, () => b);
    }
    return map;
  }

  void _openSchedule(String lineId, [String? trajetoId]) {
    setState(() {
      _selectedLineId = lineId;
      _selectedTrajetoId = trajetoId ?? '';
    });
    _tabs.animateTo(2);
  }

  void _selectOnMap(String lineId, {double? lat, double? lng}) {
    Navigator.of(context).pop(BusMapSelection(lineId: lineId, lat: lat, lng: lng));
  }

  @override
  Widget build(BuildContext context) {
    final liveCounts = _liveCountByLine();
    final firstBusMap = _firstBusByLine();

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Ônibus ao vivo · Cuiabá & VG', style: TextStyle(fontSize: 16)),
            Text(
              widget.contextLabel?.isNotEmpty == true
                  ? widget.contextLabel!
                  : (_buses.isNotEmpty
                      ? '${_buses.length} ônibus circulando agora'
                      : 'Frota em tempo real e horários'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Atualizar frota',
            icon: _loadingLive
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh),
            onPressed: _loadLive,
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: _buses.isNotEmpty ? 'Ao vivo (${_buses.length})' : 'Ao vivo'),
            const Tab(text: 'Linhas'),
            const Tab(text: 'Horários'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          _buildFrotaTab(),
          _buildLinhasTab(liveCounts, firstBusMap),
          _buildHorariosTab(liveCounts, firstBusMap),
        ],
      ),
    );
  }

  Widget _buildSearchField(String hint) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
      child: TextField(
        controller: _searchCtrl,
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: const Icon(Icons.search),
          suffixIcon: _query.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: _searchCtrl.clear,
                )
              : null,
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        ),
      ),
    );
  }

  Widget _buildFrotaTab() {
    final filtered = _query.isEmpty
        ? _buses
        : _buses.where((b) {
            final hay =
                '${b.numeroLinha} ${b.nomeLinha} ${b.nomeTrajeto ?? ''} ${b.pontoMaisProximo ?? ''} ${b.prefixo}'
                    .toLowerCase();
            return hay.contains(_query);
          }).toList();

    return Column(
      children: [
        _buildSearchField('Buscar linha (ex: 308), destino ou ponto...'),
        Expanded(
          child: _loadingLive && _buses.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : filtered.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          _buses.isEmpty
                              ? 'Nenhum ônibus ao vivo encontrado agora. Toque em atualizar.'
                              : 'Nenhum ônibus encontrado para "$_query".',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _loadLive,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                        itemCount: filtered.length,
                        itemBuilder: (_, idx) {
                          final b = filtered[idx];
                          return Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: Colors.indigo.shade700,
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: Text(
                                          b.numeroLinha,
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              b.nomeLinha,
                                              style: const TextStyle(fontWeight: FontWeight.w600),
                                            ),
                                            if (b.nomeTrajeto != null)
                                              Text(
                                                'Sentido: ${b.nomeTrajeto}',
                                                style: Theme.of(context).textTheme.bodySmall,
                                              ),
                                          ],
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: b.speedKmh >= 5
                                              ? const Color(0xFFE1F1E9)
                                              : Colors.grey.shade200,
                                          borderRadius: BorderRadius.circular(99),
                                        ),
                                        child: Text(
                                          '${b.speedKmh} km/h',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: b.speedKmh >= 5
                                                ? const Color(0xFF147153)
                                                : Colors.black54,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  if (b.pontoMaisProximo != null)
                                    Text(
                                      '📍 Próximo: ${b.pontoMaisProximo}',
                                      style: Theme.of(context).textTheme.bodySmall,
                                    ),
                                  Text(
                                    '🚌 Veículo ${b.prefixo}${b.placa != null ? ' · ${b.placa}' : ''}${b.partidaProgramada != null ? ' · Saída ${b.partidaProgramada}' : ''}',
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: FilledButton.icon(
                                          onPressed: () => _selectOnMap(b.idLinha, lat: b.lat, lng: b.lng),
                                          icon: const Icon(Icons.location_on_outlined, size: 16),
                                          label: const Text('Ver no mapa'),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      OutlinedButton.icon(
                                        onPressed: () => _openSchedule(b.idLinha, b.idTrajeto),
                                        icon: const Icon(Icons.schedule, size: 16),
                                        label: const Text('Horários'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
        ),
      ],
    );
  }

  Widget _buildLinhasTab(Map<String, int> liveCounts, Map<String, LiveBus> firstBusMap) {
    if (_loadingNetwork && _network == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final net = _network;
    if (net == null) {
      return Center(
        child: FilledButton.icon(
          onPressed: _loadNetwork,
          icon: const Icon(Icons.refresh),
          label: const Text('Tentar carregar linhas'),
        ),
      );
    }

    final lines = [...net.lines]..sort((a, b) => compareBusLineNumber(a.numero, b.numero));
    final filtered = _query.isEmpty
        ? lines
        : lines.where((l) => '${l.numero} ${l.nome}'.toLowerCase().contains(_query)).toList();

    return Column(
      children: [
        _buildSearchField('Buscar número ou nome da linha...'),
        Expanded(
          child: ListView.builder(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
            itemCount: filtered.length,
            itemBuilder: (_, idx) {
              final line = filtered[idx];
              final liveCount = liveCounts[line.id] ?? 0;
              final firstBus = firstBusMap[line.id];
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.indigo.shade700,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              line.numero,
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(line.nome, style: const TextStyle(fontWeight: FontWeight.w600)),
                          ),
                          Text(
                            liveCount > 0 ? '$liveCount ao vivo' : '0 agora',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: liveCount > 0 ? const Color(0xFF147153) : Colors.black45,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: () => _selectOnMap(
                                line.id,
                                lat: firstBus?.lat,
                                lng: firstBus?.lng,
                              ),
                              icon: const Icon(Icons.route, size: 16),
                              label: const Text('Ver rota no mapa'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          OutlinedButton.icon(
                            onPressed: () => _openSchedule(line.id),
                            icon: const Icon(Icons.schedule, size: 16),
                            label: const Text('Horários'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildHorariosTab(Map<String, int> liveCounts, Map<String, LiveBus> firstBusMap) {
    if (_loadingNetwork && _network == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final net = _network;
    if (net == null) {
      return const Center(child: Text('Não foi possível carregar os horários agora.'));
    }

    final lines = [...net.lines]..sort((a, b) => compareBusLineNumber(a.numero, b.numero));
    final currentLine =
        lines.where((l) => l.id == _selectedLineId || l.numero == _selectedLineId).firstOrNull ?? lines.firstOrNull;
    if (currentLine == null) return const SizedBox.shrink();

    final trajetos = net.trajetos.where((t) => t.idLinha == currentLine.id).toList();
    final activeTrajeto =
        trajetos.where((t) => t.id == _selectedTrajetoId).firstOrNull ?? trajetos.firstOrNull;

    final times = switch (_dayIndex) {
      1 => activeTrajeto?.horariosSabado ?? const <int>[],
      2 => activeTrajeto?.horariosDomingo ?? const <int>[],
      _ => activeTrajeto?.horariosUteis ?? const <int>[],
    };

    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey(currentLine.id),
          initialValue: currentLine.id,
          isExpanded: true,
          decoration: const InputDecoration(
            labelText: 'Linha',
            border: OutlineInputBorder(),
            isDense: true,
          ),
          items: [
            for (final line in lines)
              DropdownMenuItem(
                value: line.id,
                child: Text(
                  '${line.numero} — ${line.nome}${(liveCounts[line.id] ?? 0) > 0 ? ' (${liveCounts[line.id]} ao vivo)' : ''}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (val) {
            if (val != null) {
              setState(() {
                _selectedLineId = val;
                _selectedTrajetoId = '';
              });
            }
          },
        ),
        if (trajetos.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final t in trajetos)
                ChoiceChip(
                  label: Text('${t.sentido.toUpperCase()}${t.headsign != null ? ' · ${t.headsign}' : ''}'),
                  selected: activeTrajeto?.id == t.id,
                  onSelected: (_) => setState(() => _selectedTrajetoId = t.id),
                ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 0, label: Text('Dias úteis')),
            ButtonSegment(value: 1, label: Text('Sábados')),
            ButtonSegment(value: 2, label: Text('Domingos')),
          ],
          selected: {_dayIndex},
          onSelectionChanged: (sel) => setState(() => _dayIndex = sel.first),
        ),
        if (activeTrajeto != null) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  '${activeTrajeto.empresa ?? 'Transporte Urbano'}'
                  '${activeTrajeto.km != null ? ' · ${activeTrajeto.km!.toStringAsFixed(1)} km' : ''}'
                  '${activeTrajeto.min != null ? ' · ~${activeTrajeto.min} min' : ''}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              FilledButton.icon(
                onPressed: () {
                  final firstBus = firstBusMap[activeTrajeto.idLinha];
                  _selectOnMap(
                    activeTrajeto.idLinha,
                    lat: firstBus?.lat,
                    lng: firstBus?.lng,
                  );
                },
                icon: const Icon(Icons.location_on_outlined, size: 16),
                label: const Text('Ver rota'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Horários de saída (${times.length})',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          if (times.isEmpty)
            const Text('Sem horários programados para este dia.')
          else
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final mins in times)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3F6F4),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFD6DFDA)),
                    ),
                    child: Text(
                      formatMinutesToHHMM(mins),
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 16),
          Text(
            'Pontos do trajeto (${activeTrajeto.stopIndices.length})',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < activeTrajeto.stopIndices.length; i++)
            Builder(builder: (context) {
              final stop = net.stops[activeTrajeto.stopIndices[i]];
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  radius: 12,
                  child: Text('${i + 1}', style: const TextStyle(fontSize: 10)),
                ),
                title: Text(stop.nome, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                subtitle: stop.endereco != null
                    ? Text(stop.endereco!, style: const TextStyle(fontSize: 11))
                    : null,
              );
            }),
        ],
      ],
    );
  }
}
