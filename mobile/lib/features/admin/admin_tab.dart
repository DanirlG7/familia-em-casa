import 'package:flutter/material.dart';
import '../../core/api_config.dart';
import 'admin_service.dart';

class AdminTab extends StatefulWidget {
  const AdminTab({super.key});

  @override
  State<AdminTab> createState() => _AdminTabState();
}

class _AdminTabState extends State<AdminTab> {
  AdminSummary? _summary;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await AdminService.instance.checkAndFetch();
      if (mounted) {
        setState(() {
          _summary = res;
          _loading = false;
          if (res == null) {
            _error = 'Sua conta não tem permissão de administrador ou a API está indisponível.';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Não foi possível carregar os dados agora.';
          _loading = false;
        });
      }
    }
  }

  String _formatTime(int ts) {
    if (ts <= 0) return '—';
    final dt = DateTime.fromMillisecondsSinceEpoch(ts);
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'agora';
    if (diff.inMinutes < 60) return 'há ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'há ${diff.inHours} h';
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')} ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Carregando monitor administrativo...'),
          ],
        ),
      );
    }

    if (_error != null || _summary == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.shield_outlined, size: 48, color: Colors.grey),
              const SizedBox(height: 12),
              Text(
                _error ?? 'Sem acesso administrativo.',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.grey),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _refresh,
                icon: const Icon(Icons.refresh),
                label: const Text('Tentar novamente'),
              ),
            ],
          ),
        ),
      );
    }

    final s = _summary!;

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Banner de Identificação
          Card(
            color: const Color(0xFFF0FDF4),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: const BorderSide(color: Color(0xFFBBF7D0)),
            ),
            child: const Padding(
              padding: EdgeInsets.all(12.0),
              child: Row(
                children: [
                  Icon(Icons.admin_panel_settings, color: Color(0xFF16A34A)),
                  SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Monitor Rápido do Administrador',
                          style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF15803D)),
                        ),
                        Text(
                          'Visão ágil no celular. Para relatórios detalhados, use o painel Web.',
                          style: TextStyle(fontSize: 12, color: Color(0xFF166534)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Cards de Métricas Principais
          Row(
            children: [
              Expanded(
                child: _MetricCard(
                  icon: Icons.people,
                  color: Colors.blue,
                  label: 'Membros',
                  value: '${s.total}',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricCard(
                  icon: Icons.location_on,
                  color: Colors.green,
                  label: 'Ao Vivo',
                  value: '${s.ativos}',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricCard(
                  icon: Icons.link_off,
                  color: Colors.red,
                  label: 'Cancelados',
                  value: '${s.cancelamentos}',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _MetricCard(
                  icon: Icons.remove_red_eye,
                  color: Colors.amber.shade800,
                  label: 'Vistas',
                  value: '${s.visualizacoes}',
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Seção: Vínculos Rompidos / Cancelados
          const Text(
            'Vínculos Cancelados Recentemente',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 6),
          if (s.recentConnections.where((c) => c.tipo == 'cancelamento').isEmpty)
            Card(
              elevation: 0,
              color: Colors.grey.shade50,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: Colors.grey.shade200),
              ),
              child: const Padding(
                padding: EdgeInsets.all(14.0),
                child: Row(
                  children: [
                    Icon(Icons.check_circle_outline, color: Colors.green, size: 20),
                    SizedBox(width: 8),
                    Text('Nenhum vínculo cancelado até o momento.', style: TextStyle(fontSize: 13)),
                  ],
                ),
              ),
            )
          else
            ...s.recentConnections.where((c) => c.tipo == 'cancelamento').map((c) {
              return Card(
                elevation: 0,
                color: const Color(0xFFFEF2F2),
                margin: const EdgeInsets.only(bottom: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: const BorderSide(color: Color(0xFFFECACA)),
                ),
                child: ListTile(
                  dense: true,
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFFFEE2E2),
                    child: Icon(Icons.link_off, color: Color(0xFFDC2626), size: 18),
                  ),
                  title: Text(
                    '${c.donoNome} ➔ ${c.membroNome}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                  subtitle: Text(
                    'Cancelado por: ${c.autorNome} • ${_formatTime(c.ts)}',
                    style: const TextStyle(fontSize: 11, color: Color(0xFF991B1B)),
                  ),
                ),
              );
            }),
          const SizedBox(height: 16),

          // Seção: Quem Olhou Quem (Últimas 5)
          const Text(
            'Últimas Consultas de Localização',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 6),
          if (s.recentViews.isEmpty)
            Card(
              elevation: 0,
              color: Colors.grey.shade50,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: Colors.grey.shade200),
              ),
              child: const Padding(
                padding: EdgeInsets.all(14.0),
                child: Text('Nenhuma visualização recente auditada.', style: TextStyle(fontSize: 13)),
              ),
            )
          else
            ...s.recentViews.take(5).map((v) {
              return Card(
                elevation: 0,
                color: Colors.white,
                margin: const EdgeInsets.only(bottom: 6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(color: Colors.grey.shade200),
                ),
                child: ListTile(
                  dense: true,
                  leading: CircleAvatar(
                    backgroundColor: Colors.blue.shade50,
                    child: Icon(Icons.visibility, color: Colors.blue.shade700, size: 16),
                  ),
                  title: RichText(
                    text: TextSpan(
                      style: const TextStyle(color: Colors.black87, fontSize: 13),
                      children: [
                        TextSpan(text: v.viewerNome, style: const TextStyle(fontWeight: FontWeight.bold)),
                        const TextSpan(text: ' olhou a localização de '),
                        TextSpan(text: v.targetNome, style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF15803D))),
                      ],
                    ),
                  ),
                  subtitle: Text(
                    '${_formatTime(v.ts)} (${v.plataforma})',
                    style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                  ),
                ),
              );
            }),
          const SizedBox(height: 16),

          // Seção: Membros da Família
          const Text(
            'Membros Cadastrados',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          const SizedBox(height: 6),
          ...s.users.map((u) {
            final isAtivo = u.status == 'ativo';
            return Card(
              elevation: 0,
              color: Colors.white,
              margin: const EdgeInsets.only(bottom: 6),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: Colors.grey.shade200),
              ),
              child: ListTile(
                dense: true,
                leading: CircleAvatar(
                  backgroundColor: isAtivo ? Colors.green.shade50 : Colors.grey.shade100,
                  child: Text(
                    u.nome.isNotEmpty ? u.nome[0].toUpperCase() : '?',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: isAtivo ? Colors.green.shade800 : Colors.grey.shade600,
                    ),
                  ),
                ),
                title: Text(u.nome, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                subtitle: u.canceladoRecente
                    ? Text(
                        '⚠️ ${u.ultimoCancelamento ?? "Vínculo cancelado"}',
                        style: const TextStyle(color: Color(0xFFDC2626), fontSize: 11, fontWeight: FontWeight.w600),
                      )
                    : Text(
                        isAtivo ? '🟢 Compartilhando GPS' : '⚪ Sem compartilhamento ativo',
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                      ),
                trailing: Text(
                  '${u.autorizados} vínculo(s)',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                ),
              ),
            );
          }),
          const SizedBox(height: 20),

          // Atalho para o Painel Web Completo
          Card(
            color: const Color(0xFF1E293B),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            child: Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.desktop_windows, color: Colors.white, size: 20),
                      SizedBox(width: 8),
                      Text(
                        'Painel Detalhado na Web',
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Para ver o mapa em tela cheia, histórico completo de visualizações e relatórios avançados, acesse:',
                    style: TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black26,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '$effectiveApiUrl/admin',
                      style: const TextStyle(color: Color(0xFF67E8F9), fontSize: 12, fontFamily: 'monospace'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          Text(
            label,
            style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
          ),
        ],
      ),
    );
  }
}
