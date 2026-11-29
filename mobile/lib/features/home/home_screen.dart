import 'package:flutter/material.dart';

import '../../core/api_config.dart';
import '../../core/notifications.dart';
import '../../core/push_service.dart';
import '../../core/ui.dart';
import '../auth/auth_service.dart';
import '../home_alert/home_alert_controller.dart';
import '../location/location_source.dart';
import '../location/share_controller.dart';
import '../map/map_people_controller.dart';
import '../map/map_tab.dart';
import '../sharing/my_sharing_tab.dart';
import '../sharing/shared_with_me_tab.dart';
import '../sharing/sharing_service.dart';

/// Passo 6: aviso opcional de chegada em casa.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.auth});
  final AuthService auth;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _service = SharingService();
  late final ShareController _share;
  late final MapPeopleController _people;
  late final HomeAlertController _alert;

  @override
  void initState() {
    super.initState();
    // Deslocamento fictício pequeno e diferente por pessoa, para os marcadores não se sobreporem.
    final h = (widget.auth.currentUser!.uid.hashCode % 5) * 0.0002;
    _share = ShareController(source: createLocationSource(dLat: h, dLng: -h));
    widget.auth.ensureProfile();
    _share.init();
    PushService.instance.registrar();
    _alert = HomeAlertController(share: _share)..start();
    _people = MapPeopleController()
      ..onArrival = (nome, ts) {
        final st = WidgetsBinding.instance.lifecycleState;
        final primeiroPlano = st == null || st == AppLifecycleState.resumed;
        // Com push ativo, o sistema já mostra o aviso quando o app está em segundo plano.
        if (!kPushAtivo || primeiroPlano) Notifications.instance.avisarChegada(nome);
        if (mounted && primeiroPlano) snack(context, '$nome chegou em casa.');
      }
      ..start();
  }

  @override
  void dispose() {
    _people.dispose();
    _alert.dispose();
    _share.dispose();
    super.dispose();
  }

  Future<void> _sair() async {
    await _share.stopForSignOut();
    await PushService.instance.desregistrar();
    await widget.auth.signOut();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Família em Casa'),
          actions: [IconButton(tooltip: 'Sair', icon: const Icon(Icons.logout), onPressed: _sair)],
          bottom: const TabBar(tabs: [
            Tab(text: 'Mapa'),
            Tab(text: 'Compartilhar'),
            Tab(text: 'Comigo'),
          ]),
        ),
        body: TabBarView(children: [
          MapTab(controller: _people),
          MySharingTab(service: _service, controller: _share, alert: _alert),
          SharedWithMeTab(service: _service),
        ]),
      ),
    );
  }
}
