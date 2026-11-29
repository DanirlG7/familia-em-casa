import 'firebase_config.dart' show kUseEmulator;

/// URL do painel/API na Vercel (ex.: https://familia-xxx.vercel.app), sem barra no fim.
///   --dart-define=API_BASE_URL=https://...
const String kApiBaseUrl = String.fromEnvironment('API_BASE_URL');
const String kDefaultApiUrl = 'https://project-t0anb.vercel.app';

String get effectiveApiUrl => kApiBaseUrl.isNotEmpty ? kApiBaseUrl : kDefaultApiUrl;

/// Push só funciona com projeto Firebase REAL e a API publicada; no emulador fica desligado.
const bool kPushAtivo = kApiBaseUrl != '' && !kUseEmulator;
