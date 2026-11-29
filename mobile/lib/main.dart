import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'core/firebase_config.dart';
import 'core/notifications.dart';
import 'features/auth/auth_service.dart';
import 'features/auth/login_screen.dart';
import 'features/home/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String? startupError;
  try {
    await initFirebase();
  } catch (e) {
    startupError = e.toString();
  }
  await Notifications.instance.init();
  runApp(FamiliaApp(startupError: startupError));
}

class FamiliaApp extends StatelessWidget {
  const FamiliaApp({super.key, this.startupError});
  final String? startupError;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Família em Casa',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: startupError != null
          ? Scaffold(
              appBar: AppBar(title: const Text('Família em Casa')),
              body: Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    'Não foi possível iniciar o aplicativo:\n$startupError',
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
            )
          : AuthGate(auth: AuthService()),
    );
  }
}

class AuthGate extends StatelessWidget {
  const AuthGate({super.key, required this.auth});
  final AuthService auth;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: auth.authState,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        return snap.hasData ? HomeScreen(auth: auth) : LoginScreen(auth: auth);
      },
    );
  }
}
