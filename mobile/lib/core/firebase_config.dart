import 'dart:io' show Platform;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';

import '../firebase_options.dart';

/// Rode com --dart-define=USE_EMULATOR=true para usar o emulador local.
const bool kUseEmulator = bool.fromEnvironment('USE_EMULATOR', defaultValue: false);

const _projectId = 'demo-familia-localizacao';

/// Android Emulator enxerga o computador em 10.0.2.2; iOS Simulator em 127.0.0.1.
/// Em celular físico, passe --dart-define=EMULATOR_HOST=<IP do seu computador>.
String get emulatorHost {
  const fromEnv = String.fromEnvironment('EMULATOR_HOST');
  if (fromEnv.isNotEmpty) return fromEnv;
  return Platform.isAndroid ? '10.0.2.2' : '127.0.0.1';
}

/// Opções fictícias, válidas só para o emulador (projeto "demo-").
FirebaseOptions get _emulatorOptions => FirebaseOptions(
      apiKey: 'demo-api-key',
      appId: '1:000000000000:android:0000000000000000',
      messagingSenderId: '000000000000',
      projectId: _projectId,
      databaseURL: 'http://$emulatorHost:9000?ns=$_projectId-default-rtdb',
    );

Future<void> initFirebase() async {
  if (kUseEmulator) {
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: _emulatorOptions);
      }
    } on FirebaseException catch (e) {
      if (e.code != 'duplicate-app') rethrow;
    }
    await FirebaseAuth.instance.useAuthEmulator(emulatorHost, 9099);
    FirebaseDatabase.instance.useDatabaseEmulator(emulatorHost, 9000);
  } else {
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      }
    } on FirebaseException catch (e) {
      // No Android com google-services.json, o FirebaseInitProvider nativo
      // já pode ter criado a instância [DEFAULT] antes do Dart iniciar.
      if (e.code != 'duplicate-app') rethrow;
    }
  }
}
