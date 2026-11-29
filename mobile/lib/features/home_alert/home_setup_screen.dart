import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../core/ui.dart';
import '../map/base_layers.dart';
import 'home_alert_controller.dart';

class HomeSetupScreen extends StatefulWidget {
  const HomeSetupScreen({super.key, required this.alert});
  final HomeAlertController alert;

  @override
  State<HomeSetupScreen> createState() => _HomeSetupScreenState();
}

class _HomeSetupScreenState extends State<HomeSetupScreen> {
  final _map = MapController();
  LatLng? _ponto;
  double _raio = 150;
  bool _salvando = false;

  @override
  void initState() {
    super.initState();
    final c = widget.alert.casa;
    if (c != null) {
      _ponto = LatLng(c.lat, c.lng);
      _raio = c.raio.clamp(50, 500).toDouble();
    }
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  LatLng get _centroInicial {
    if (_ponto != null) return _ponto!;
    final f = widget.alert.share.lastFix;
    if (f != null) return LatLng(f.lat, f.lng);
    return const LatLng(-15.601, -56.097);
  }

  void _usarPosicaoAtual() {
    final f = widget.alert.share.lastFix;
    if (f == null) {
      snack(context, 'Inicie o compartilhamento para usar a posição atual, ou toque no mapa.');
      return;
    }
    final p = LatLng(f.lat, f.lng);
    setState(() => _ponto = p);
    _map.move(p, 17);
  }

  Future<void> _salvar() async {
    final p = _ponto;
    if (p == null) return;
    setState(() => _salvando = true);
    try {
      await widget.alert.setCasa(p.latitude, p.longitude, _raio);
      if (mounted) Navigator.pop(context);
    } on FirebaseException {
      if (mounted) snack(context, 'Não foi possível salvar. Verifique a conexão.');
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  Future<void> _remover() async {
    final ok = await confirmar(
      context,
      titulo: 'Remover casa?',
      texto: 'O aviso de chegada será desligado.',
      ok: 'Remover',
    );
    if (!ok) return;
    try {
      await widget.alert.removeCasa();
      if (mounted) Navigator.pop(context);
    } on FirebaseException {
      if (mounted) snack(context, 'Não foi possível remover. Verifique a conexão.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Minha casa')),
      body: Column(
        children: [
          Expanded(
            child: FlutterMap(
              mapController: _map,
              options: MapOptions(
                initialCenter: _centroInicial,
                initialZoom: 16,
                maxZoom: 18,
                onTap: (_, p) => setState(() => _ponto = p),
              ),
              children: [
                ...tomtomTile(),
                if (_ponto != null)
                  CircleLayer(circles: [
                    CircleMarker(
                      point: _ponto!,
                      radius: _raio,
                      useRadiusInMeter: true,
                      color: cs.primary.withOpacity(0.15),
                      borderColor: cs.primary,
                      borderStrokeWidth: 2,
                    ),
                  ]),
                if (_ponto != null)
                  MarkerLayer(markers: [
                    Marker(
                      point: _ponto!,
                      width: 40,
                      height: 40,
                      child: Icon(Icons.home, color: cs.primary, size: 36),
                    ),
                  ]),
                ...tomtomAttribution(),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_ponto == null
                      ? 'Toque no mapa para marcar sua casa.'
                      : 'Casa marcada. Toque em outro ponto para mudar.'),
                  Row(children: [
                    const Text('Raio'),
                    Expanded(
                      child: Slider(
                        min: 50,
                        max: 500,
                        divisions: 45,
                        value: _raio,
                        label: '${_raio.round()} m',
                        onChanged: (v) => setState(() => _raio = v),
                      ),
                    ),
                    Text('${_raio.round()} m'),
                  ]),
                  Wrap(
                    spacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _usarPosicaoAtual,
                        icon: const Icon(Icons.my_location),
                        label: const Text('Usar minha posição'),
                      ),
                      FilledButton(
                        onPressed: (_ponto == null || _salvando) ? null : _salvar,
                        child: const Text('Salvar'),
                      ),
                      if (widget.alert.casa != null)
                        TextButton(onPressed: _remover, child: const Text('Remover casa')),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'A localização da sua casa fica guardada só para você; '
                    'seus familiares não a veem.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
