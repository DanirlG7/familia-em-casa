# Configuração nativa para localização real (só quando sair do modo teste)

No modo teste (emulador + posições fictícias) NADA disto é necessário.
Faça antes de usar `--dart-define=FAKE_LOCATION=false`.

## Android — `android/app/src/main/AndroidManifest.xml`
Dentro de `<manifest>` (fora de `<application>`):
```xml
<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>
<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>
<uses-permission android:name="android.permission.FOREGROUND_SERVICE"/>
<uses-permission android:name="android.permission.FOREGROUND_SERVICE_LOCATION"/>
<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
```
- O compartilhamento usa um serviço em primeiro plano com notificação visível.
- Android 13+: sem a permissão de notificações o serviço roda, mas a notificação
  fica oculta. Pedir essa permissão entra no passo de notificações (aviso de chegada).
- `compileSdk`/`targetSdk` 34 ou superior em `android/app/build.gradle`.

## iOS — `ios/Runner/Info.plist`
```xml
<key>NSLocationWhenInUseUsageDescription</key>
<string>O app usa sua localização para mostrar à sua família onde você está, somente quando você ativa o compartilhamento.</string>
<key>NSLocationAlwaysAndWhenInUseUsageDescription</key>
<string>Para continuar compartilhando com a tela apagada durante o deslocamento, somente enquanto o compartilhamento está ativo.</string>
<key>UIBackgroundModes</key>
<array><string>location</string></array>
```
- Esta versão pede "Ao usar o app" e mantém o envio em segundo plano enquanto o
  compartilhamento foi iniciado com o app aberto (aparece o indicador azul).
  Se o iOS encerrar o app, o envio para até a pessoa abrir de novo.
- Retomar sozinho depois de o app ser encerrado exige "Sempre" e mudanças de
  revisão da App Store; fica para uma fase futura.

## Ordem segura para ir ao real
1. Regras publicadas no Firebase e testadas (`npm run test:rules`).
2. Teste com FAKE_LOCATION (padrão no emulador).
3. Teste com GPS real contra o EMULADOR (`--dart-define=USE_EMULATOR=true --dart-define=FAKE_LOCATION=false`).
4. Só então projeto Firebase real.

## Notificações locais (aviso de chegada) — Android
O pacote `flutter_local_notifications` exige *core library desugaring*.
Em `android/app/build.gradle` (Groovy):
```gradle
android {
    compileOptions {
        coreLibraryDesugaringEnabled true
        sourceCompatibility JavaVersion.VERSION_1_8
        targetCompatibility JavaVersion.VERSION_1_8
    }
}
dependencies {
    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.0.4'
}
```
(Em `build.gradle.kts`: `isCoreLibraryDesugaringEnabled = true` e `coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")`.)
A permissão `POST_NOTIFICATIONS` já está na lista acima; o app a pede ao tocar em Iniciar.

## iOS
Nada extra no Info.plist para notificações locais; o app pede permissão ao tocar em Iniciar.
