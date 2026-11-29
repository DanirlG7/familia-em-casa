import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import '../../core/ui.dart';
import 'home_alert_controller.dart';
import 'home_setup_screen.dart';

class HomeAlertCard extends StatelessWidget {
  const HomeAlertCard({super.key, required this.controller});
  final HomeAlertController controller;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final c = controller.casa;
        return Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  const Icon(Icons.home_outlined),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('Aviso de chegada em casa',
                        style: Theme.of(context).textTheme.titleMedium),
                  ),
                ]),
                const SizedBox(height: 4),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(c == null ? 'Casa não definida' : 'Casa definida (raio ${c.raio.round()} m)'),
                  trailing: TextButton(
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => HomeSetupScreen(alert: controller)),
                    ),
                    child: Text(c == null ? 'Definir' : 'Alterar'),
                  ),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Avisar minha família quando eu chegar'),
                  subtitle: const Text(
                    'Opcional. Só vale com o compartilhamento Ativo, e só quem você autorizou recebe.',
                  ),
                  value: controller.aviso && c != null,
                  onChanged: c == null
                      ? null
                      : (v) async {
                          try {
                            await controller.setAviso(v);
                          } on FirebaseException {
                            if (context.mounted) snack(context, 'Não foi possível salvar.');
                          }
                        },
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
