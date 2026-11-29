import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/ui.dart';
import 'invite_code.dart';
import '../location/share_controller.dart';
import 'share_control_card.dart';
import '../home_alert/home_alert_card.dart';
import '../home_alert/home_alert_controller.dart';
import 'sharing_service.dart';

String _fmt(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms);
  String p(int n) => n.toString().padLeft(2, '0');
  return '${p(d.day)}/${p(d.month)} ${p(d.hour)}:${p(d.minute)}';
}

class MySharingTab extends StatelessWidget {
  const MySharingTab({super.key, required this.service, required this.controller, required this.alert});
  final SharingService service;
  final ShareController controller;
  final HomeAlertController alert;

  Future<void> _convidar(BuildContext context) async {
    try {
      final code = await service.criarConvite();
      if (!context.mounted) return;
      await showDialog<void>(context: context, builder: (_) => _CodigoDialog(codigo: code));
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
        ShareControlCard(controller: controller),
        const SizedBox(height: 12),
        HomeAlertCard(controller: alert),
        const SizedBox(height: 16),
        Text(
          'Você escolhe quem vê sua localização. Ninguém vê nada sem sua aprovação, '
          'e você pode remover alguém a qualquer momento.',
          style: tt.bodyMedium,
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () => _convidar(context),
          icon: const Icon(Icons.person_add),
          label: const Text('Convidar familiar'),
        ),
        const SizedBox(height: 24),
        Text('Convites', style: tt.titleMedium),
        const SizedBox(height: 8),
        StreamBuilder<List<String>>(
          stream: service.meusConvites(),
          builder: (context, snap) {
            final codes = snap.data ?? const <String>[];
            if (codes.isEmpty) return const Text('Nenhum convite pendente.');
            return Column(children: [for (final c in codes) _ConviteTile(code: c, service: service)]);
          },
        ),
        const SizedBox(height: 24),
        Text('Quem pode ver minha localização', style: tt.titleMedium),
        const SizedBox(height: 8),
        StreamBuilder<Map<String, String>>(
          stream: service.autorizados(),
          builder: (context, snap) {
            final m = snap.data ?? const <String, String>{};
            if (m.isEmpty) return const Text('Ninguém ainda.');
            return Column(
              children: [
                for (final e in m.entries)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(child: Icon(Icons.person)),
                    title: Text(e.value),
                    trailing: IconButton(
                      tooltip: 'Remover acesso',
                      icon: const Icon(Icons.person_remove),
                      onPressed: () async {
                        final ok = await confirmar(
                          context,
                          titulo: 'Remover ${e.value}?',
                          texto: 'Essa pessoa deixa de ver sua localização imediatamente.',
                          ok: 'Remover',
                        );
                        if (ok) await service.revogar(e.key);
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _ConviteTile extends StatelessWidget {
  const _ConviteTile({required this.code, required this.service});
  final String code;
  final SharingService service;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DatabaseEvent>(
      stream: service.convite(code),
      builder: (context, snap) {
        if (!snap.hasData) return const SizedBox.shrink();
        final v = snap.data!.snapshot.value;
        if (v is! Map) {
          // Convite apagado: remove só o registro local.
          WidgetsBinding.instance.addPostFrameCallback((_) => service.limparConviteLocal(code));
          return const SizedBox.shrink();
        }
        final expira = (v['expira'] as num).toInt();
        final usado = v['usado'] == true;

        if (usado) {
          final nome = (v['aceitoNome'] as String?) ?? 'Alguém';
          final viewer = v['aceitoPor'] as String;
          return Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$nome aceitou seu convite.', style: Theme.of(context).textTheme.titleSmall),
                  const SizedBox(height: 4),
                  const Text('Permitir que veja sua localização quando você compartilhar?'),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(onPressed: () => service.removerConvite(code), child: const Text('Recusar')),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: () => service.aprovar(code: code, viewerUid: viewer, viewerNome: nome),
                        child: const Text('Permitir'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        }

        final expirado = DateTime.now().millisecondsSinceEpoch > expira;
        return ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(expirado ? Icons.timer_off : Icons.hourglass_top),
          title: Text(InviteCode.formatar(code)),
          subtitle: Text(expirado ? 'Expirou em ${_fmt(expira)}' : 'Aguardando · válido até ${_fmt(expira)}'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (!expirado)
                IconButton(
                  tooltip: 'Copiar',
                  icon: const Icon(Icons.copy),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: InviteCode.formatar(code)));
                    snack(context, 'Código copiado.');
                  },
                ),
              IconButton(
                tooltip: expirado ? 'Remover' : 'Cancelar convite',
                icon: const Icon(Icons.close),
                onPressed: () => service.removerConvite(code),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CodigoDialog extends StatelessWidget {
  const _CodigoDialog({required this.codigo});
  final String codigo;

  @override
  Widget build(BuildContext context) {
    final texto = InviteCode.formatar(codigo);
    return AlertDialog(
      title: const Text('Convite criado'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SelectableText(texto, style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 12),
          const Text(
            'Envie este código só para a pessoa que você quer convidar. '
            'Vale por 48 horas e só pode ser usado uma vez. Mesmo após ela aceitar, '
            'você ainda precisa aprovar.',
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: texto));
            snack(context, 'Código copiado.');
          },
          child: const Text('Copiar'),
        ),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Fechar')),
      ],
    );
  }
}
