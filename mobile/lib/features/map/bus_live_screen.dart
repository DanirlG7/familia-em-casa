import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

enum BusLivePanel { frota, linhas, pontos }

extension BusLivePanelUrl on BusLivePanel {
  String get url => switch (this) {
        BusLivePanel.frota => 'https://pontoos.com.br/',
        BusLivePanel.linhas => 'https://pontoos.com.br/?painel=linhas',
        BusLivePanel.pontos => 'https://pontoos.com.br/?painel=pontos',
      };

  String get label => switch (this) {
        BusLivePanel.frota => 'Frota',
        BusLivePanel.linhas => 'Linhas',
        BusLivePanel.pontos => 'Pontos',
      };
}

/// Tela modal embutida para consultar linhas, pontos e horários de ônibus no Ponto.OS
/// sem sair do aplicativo Família em Casa.
class BusLiveScreen extends StatefulWidget {
  const BusLiveScreen({
    super.key,
    this.initialPanel = BusLivePanel.frota,
    this.contextLabel,
  });

  final BusLivePanel initialPanel;
  final String? contextLabel;

  @override
  State<BusLiveScreen> createState() => _BusLiveScreenState();
}

class _BusLiveScreenState extends State<BusLiveScreen> {
  late final WebViewController _web;
  late BusLivePanel _panel;
  int _progress = 0;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    _panel = widget.initialPanel;
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(const Color(0xFF0A0808))
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (p) {
            if (mounted) setState(() => _progress = p);
          },
          onPageStarted: (_) {
            if (mounted) setState(() => _hasError = false);
          },
          onWebResourceError: (err) {
            if (mounted && err.isForMainFrame == true) {
              setState(() => _hasError = true);
            }
          },
        ),
      )
      ..loadRequest(Uri.parse(_panel.url));
  }

  void _selectPanel(BusLivePanel next) {
    setState(() {
      _panel = next;
      _hasError = false;
      _progress = 10;
    });
    _web.loadRequest(Uri.parse(next.url));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Ônibus ao vivo · Cuiabá', style: TextStyle(fontSize: 16)),
            if (widget.contextLabel != null && widget.contextLabel!.isNotEmpty)
              Text(
                widget.contextLabel!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Recarregar',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              setState(() {
                _hasError = false;
                _progress = 10;
              });
              _web.reload();
            },
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: Row(
              children: [
                for (final p in BusLivePanel.values) ...[
                  ChoiceChip(
                    label: Text(p.label),
                    selected: _panel == p,
                    onSelected: (_) => _selectPanel(p),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          if (_progress > 0 && _progress < 100 && !_hasError)
            LinearProgressIndicator(value: _progress / 100),
          Expanded(
            child: _hasError
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.wifi_off, size: 48, color: Colors.grey),
                          const SizedBox(height: 12),
                          const Text(
                            'Não foi possível carregar o mapa de ônibus agora.',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: () => _selectPanel(_panel),
                            icon: const Icon(Icons.refresh),
                            label: const Text('Tentar novamente'),
                          ),
                        ],
                      ),
                    ),
                  )
                : WebViewWidget(controller: _web),
          ),
        ],
      ),
    );
  }
}
