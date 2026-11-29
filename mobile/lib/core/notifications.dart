import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Notificações locais (aviso de chegada de familiares).
/// Aviso com o app totalmente fechado exige push (FCM) a partir de um servidor: etapa futura.
class Notifications {
  Notifications._();
  static final instance = Notifications._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ok = false;

  Future<void> init() async {
    try {
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      const ios = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      await _plugin.initialize(const InitializationSettings(android: android, iOS: ios));
      // Canal usado também pelos pushes do servidor (channelId "chegadas").
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(const AndroidNotificationChannel(
            'chegadas',
            'Avisos de chegada',
            description: 'Avisa quando alguém da família chega em casa.',
            importance: Importance.high,
          ));
      _ok = true;
    } catch (_) {
      _ok = false; // sem notificações, o app continua funcionando
    }
  }

  /// Android 13+ e iOS pedem permissão em tempo de execução.
  Future<void> pedirPermissao() async {
    if (!_ok) return;
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      await _plugin
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: false, sound: true);
    } catch (_) {}
  }

  Future<void> avisarChegada(String nome) async {
    if (!_ok) return;
    const details = NotificationDetails(
      android: AndroidNotificationDetails(
        'chegadas',
        'Avisos de chegada',
        channelDescription: 'Avisa quando alguém da família chega em casa.',
        importance: Importance.high,
        priority: Priority.high,
      ),
      iOS: DarwinNotificationDetails(),
    );
    try {
      await _plugin.show(nome.hashCode & 0x7fffffff, 'Chegou em casa', '$nome chegou em casa.', details);
    } catch (_) {}
  }
}
