import 'package:flutter/material.dart';

import '../../core/api_config.dart';
import '../../core/notifications.dart';
import '../../core/push_service.dart';
import '../../core/ui.dart';
import '../admin/admin_service.dart';
import '../admin/admin_tab.dart';
import '../auth/auth_service.dart';
import '../home_alert/home_alert_controller.dart';
import '../location/location_source.dart';
import '../location/share_controller.dart';
import '../map/map_people_controller.dart';
import '../map/map_tab.dart';
import '../sharing/my_sharing_tab.dart';
import '../sharing/shared_with_me_tab.dart';
import '../sharing/sharing_service.dart';

/// Passo 6: aviso opcional de chegada em casa + Monitor do Administrador.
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
  bool _isAdmin = false;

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

    // Verifica se a conta logada tem perfil de Administrador
    AdminService.instance.checkAndFetch().then((summary) {
      if (mounted && summary != null) {
        setState(() => _isAdmin = true);
      }
    });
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
    final tabCount = _isAdmin ? 4 : 3;
    return DefaultTabController(
      key: ValueKey('tabs_$tabCount'),
      length: tabCount,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Família em Casa'),
          actions: [
            if (_isAdmin)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4.0),
                child: Chip(
                  avatar: Icon(Icons.shield, size: 14, color: Colors.green),
                  label: Text('Admin', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            IconButton(tooltip: 'Sair', icon: const Icon(Icons.logout), onPressed: _sair),
          ],
          bottom: TabBar(
            isScrollable: _isAdmin,
            tabs: [
              const Tab(text: 'Mapa'),
              const Tab(text: 'Compartilhar'),
              const Tab(text: 'Comigo'),
              if (_isAdmin) const Tab(text: 'Admin'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            MapTab(controller: _people),
            MySharingTab(service: _service, controller: _share, alert: _alert),
            SharedWithMeTab(service: _service),
            if (_isAdmin) const AdminTab(),
          ],
        ),
      ),
    );
  }
}
