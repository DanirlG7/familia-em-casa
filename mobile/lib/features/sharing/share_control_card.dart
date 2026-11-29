import 'package:flutter/material.dart';

import '../../core/notifications.dart';
import '../../core/ui.dart';
import '../location/location_source.dart';
import '../location/share_controller.dart';

String _hora(DateTime d) {
  String p(int n) => n.toString().padLeft(2, '0');
  return '${p(d.hour)}:${p(d.minute)}:${p(d.second)}';
}

class ShareControlCard extends StatelessWidget {
  const ShareControlCard({super.key, required this.controller});
  final ShareController controller;

  Future<void> _iniciar(BuildContext context) async {
    final ok = await confirmar(
      context,
      titulo: 'Iniciar compartilhamento?',
      texto: controller.source.isFake
          ? 'MODO TESTE: serão enviadas posições fictícias, não a sua localização real.'
          : 'Para compartilhar durante o deslocamento, o app usa a localização do celular '
              'mesmo com a tela apagada, e mostra um aviso enquanto estiver ativo. '
              'Só as pessoas que você autorizou veem sua posição. Você pode pausar ou '
              'encerrar quando quiser.\n\n'
              'O sistema pode atrasar atualizações por bateria, sinal ou permissões. '
              'O administrador da hospedagem pode ter acesso técnico aos dados guardados. '
              'Este app não é um serviço de emergência.',
      ok: 'Iniciar',
    );
    if (ok) {
      await Notifications.instance.pedirPermissao();
      await controller.start();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final s = controller.status;
        final (cor, rotulo) = switch (s) {
          ShareStatus.ativo => (Colors.green, 'Ativo'),
          ShareStatus.pausado => (Colors.orange, 'Pausado'),
          ShareStatus.encerrado => (Colors.grey, 'Encerrado'),
        };
        return Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.my_location, color: cor),
                    const SizedBox(width: 8),
                    Expanded(child: Text('Minha localização', style: Theme.of(context).textTheme.titleMedium)),
                    Chip(label: Text(rotulo), backgroundColor: cor.withOpacity(0.15), side: BorderSide.none),
                  ],
                ),
                if (controller.source.isFake) ...[
                  const SizedBox(height: 8),
                  Text('Modo teste: posições fictícias.', style: TextStyle(color: cs.tertiary)),
                ],
                const SizedBox(height: 8),
                Text(switch (s) {
                  ShareStatus.ativo => controller.lastSent == null
                      ? 'Obtendo a primeira posição…'
                      : 'Última posição enviada às ${_hora(controller.lastSent!)}.',
                  ShareStatus.pausado => 'Nada é enviado e ninguém vê sua posição.',
                  ShareStatus.encerrado => 'Você não está compartilhando.',
                }),
                if (controller.error != null) ...[
                  const SizedBox(height: 8),
                  Text(controller.error!, style: TextStyle(color: cs.error)),
                  if (controller.canOpenSettings)
                    TextButton(
                      onPressed: GeolocatorSource.abrirConfiguracoes,
                      child: const Text('Abrir configurações'),
                    ),
                ],
                const SizedBox(height: 12),
                if (controller.busy)
                  const LinearProgressIndicator()
                else
                  Wrap(
                    spacing: 8,
                    children: [
                      if (s == ShareStatus.encerrado)
                        FilledButton.icon(
                          onPressed: () => _iniciar(context),
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('Iniciar'),
                        ),
                      if (s == ShareStatus.pausado)
                        FilledButton.icon(
                          onPressed: controller.start,
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('Retomar'),
                        ),
                      if (s == ShareStatus.ativo)
                        OutlinedButton.icon(
                          onPressed: controller.pause,
                          icon: const Icon(Icons.pause),
                          label: const Text('Pausar'),
                        ),
                      if (s != ShareStatus.encerrado)
                        TextButton.icon(
                          onPressed: () async {
                            final ok = await confirmar(
                              context,
                              titulo: 'Encerrar compartilhamento?',
                              texto: 'O app para de enviar e sua última posição é apagada.',
                              ok: 'Encerrar',
                            );
                            if (ok) await controller.end();
                          },
                          icon: const Icon(Icons.stop),
                          label: const Text('Encerrar'),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
