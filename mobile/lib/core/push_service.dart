import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:http/http.dart' as http;

import 'api_config.dart';

/// Push (FCM) para o aviso de chegada com o app fechado.
/// O envio é feito pelo servidor (Vercel); aqui só registramos o token do aparelho
/// e pedimos ao servidor que avise quando chegamos em casa.
class PushService {
  PushService._();
  static final instance = PushService._();

  StreamSubscription<String>? _refreshSub;
  String? _tokenKey;

  Future<void> registrar() async {
    if (!kPushAtivo) return;
    try {
      final m = FirebaseMessaging.instance;
      await m.requestPermission();
      final token = await m.getToken();
      if (token != null) await _salvar(token);
      await _refreshSub?.cancel();
      _refreshSub = m.onTokenRefresh.listen(_salvar);
    } catch (_) {
      // Sem push o app continua funcionando (avisos só com o app aberto).
    }
  }

  Future<void> _salvar(String token) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    final key = sha256.convert(utf8.encode(token)).toString(); // chave válida no RTDB
    _tokenKey = key;
    await FirebaseDatabase.instance.ref('push_tokens/$uid/$key').set({
      'token': token,
      'plataforma': Platform.isIOS ? 'ios' : 'android',
      'ts': ServerValue.timestamp,
    });
  }

  /// Ao sair da conta: este aparelho deixa de receber avisos dessa conta.
  Future<void> desregistrar() async {
    if (!kPushAtivo) return;
    try {
      await _refreshSub?.cancel();
      _refreshSub = null;
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null && _tokenKey != null) {
        await FirebaseDatabase.instance.ref('push_tokens/$uid/$_tokenKey').remove();
      }
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
    _tokenKey = null;
  }

  /// Pede ao servidor para avisar a família. O servidor confere tudo no banco
  /// (status ativo, aviso ligado, evento recente) e ignora pedidos inválidos.
  Future<void> notificarChegada() async {
    if (!kPushAtivo) return;
    try {
      final idToken = await FirebaseAuth.instance.currentUser?.getIdToken();
      if (idToken == null) return;
      await http
          .post(Uri.parse('$kApiBaseUrl/api/notify-arrival'), headers: {'Authorization': 'Bearer $idToken'})
          .timeout(const Duration(seconds: 10));
    } catch (_) {}
  }
}
