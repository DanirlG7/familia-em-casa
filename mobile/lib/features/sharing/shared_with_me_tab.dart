import 'package:flutter/material.dart';

import '../../core/ui.dart';
import 'sharing_service.dart';

class SharedWithMeTab extends StatelessWidget {
  const SharedWithMeTab({super.key, required this.service});
  final SharingService service;

  Future<void> _digitarCodigo(BuildContext context) async {
    final ctrl = TextEditingController();
    final entrada = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Tenho um código'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(hintText: 'XXXXX-XXXXX', border: OutlineInputBorder()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Aceitar')),
        ],
      ),
    );
    ctrl.dispose();
    if (entrada == null || !context.mounted) return;
    try {
      final nome = await service.aceitarConvite(entrada);
      if (context.mounted) {
        snack(context, 'Pedido enviado. $nome precisa aprovar para você ver a localização.');
      }
    } on SharingFailure catch (e) {
      if (context.mounted) snack(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Aqui ficam as pessoas que escolheram compartilhar a localização com você. '
          'O mapa chega no próximo passo.',
          style: tt.bodyMedium,
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () => _digitarCodigo(context),
          icon: const Icon(Icons.vpn_key),
          label: const Text('Tenho um código'),
        ),
        const SizedBox(height: 24),
        Text('Compartilham comigo', style: tt.titleMedium),
        const SizedBox(height: 8),
        StreamBuilder<List<String>>(
          stream: service.compartilhamComigo(),
          builder: (context, snap) {
            final owners = snap.data ?? const <String>[];
            if (owners.isEmpty) return const Text('Ninguém compartilha com você ainda.');
            return Column(
              children: [
                for (final uid in owners)
                  StreamBuilder<String?>(
                    stream: service.nomeDe(uid),
                    builder: (context, s) {
                      final nome = s.data ?? 'Familiar';
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const CircleAvatar(child: Icon(Icons.person_pin_circle)),
                        title: Text(nome),
                        subtitle: const Text('Você verá no mapa quando ela ativar o compartilhamento.'),
                        trailing: TextButton(
                          onPressed: () async {
                            final ok = await confirmar(
                              context,
                              titulo: 'Parar de ver $nome?',
                              texto: 'Você deixa de ver essa pessoa. Para voltar, ela precisa convidar de novo.',
                              ok: 'Parar de ver',
                            );
                            if (ok) await service.pararDeVer(uid);
                          },
                          child: const Text('Sair'),
                        ),
                      );
                    },
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
