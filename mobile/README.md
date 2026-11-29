# Passo 2 — App Flutter: cadastro e login

## Primeira vez (gera as pastas android/ e ios/)
```bash
cd mobile
flutter create . --platforms=android,ios --org br.com.familia --project-name familia_localizacao
flutter pub get
```
(`flutter create .` não sobrescreve `lib/` nem `pubspec.yaml` existentes; se pedir, mantenha os nossos.)

## Rodar contra o emulador (dados fictícios)
1. Em `firebase/`: `npm run emulators` e, em outro terminal, `npm run seed`.
2. Em `mobile/`:
```bash
flutter run --dart-define=USE_EMULATOR=true
```
- Android Emulator: usa `10.0.2.2` automaticamente. iOS Simulator: `127.0.0.1`.
- Celular físico: `--dart-define=EMULATOR_HOST=<IP do computador na rede>`.
- Login de teste: `ana@teste.local` / `teste123` (também bruno e carla).

Se o Android recusar a conexão HTTP com o emulador, adicione
`android:usesCleartextTraffic="true"` em `<application>` no
`android/app/src/debug/AndroidManifest.xml` (somente debug).

## Testes
```bash
flutter test
```

## Projeto real (depois)
`flutterfire configure` gera `firebase_options.dart`; troque `Firebase.initializeApp()`
em `firebase_config.dart` para usar `DefaultFirebaseOptions.currentPlatform`.
Ative Email/Senha em Authentication e publique `database.rules.json`.

## O que este passo cobre
- Cadastro com nome, e-mail, senha, confirmação de 18+ e ciência da privacidade
  (inclui o aviso de acesso técnico do administrador e de não ser serviço de emergência).
- Login, recuperação de senha, sair, e tela que reage ao estado de login.
- Ao cadastrar: cria `users/{uid}` e `sharing/{uid}` com status `encerrado`.

---
## Passo 3 — Convites e escolha de quem vê
Fluxo (sempre sob controle do dono):
1. Ana toca em **Convidar familiar** e recebe um código de 10 caracteres (48 h, uso único).
2. Bruno toca em **Tenho um código** e digita. Isso só envia um *pedido*.
3. Ana vê "Bruno aceitou seu convite" e toca em **Permitir** (ou **Recusar**).
4. Ana pode **remover** Bruno quando quiser; Bruno pode **Sair** quando quiser.

Antes de rodar, reinicie o emulador (`firebase/`) para carregar as regras novas e rode `npm run seed`.
Para testar o fluxo com 2 pessoas: use dois emuladores/simuladores, ou entre como `bruno@teste.local`
em um e como `ana@teste.local` no outro.

---
## Passo 4 — Iniciar, pausar e encerrar (+ envio da posição)
```bash
flutter pub get
flutter run --dart-define=USE_EMULATOR=true      # posições FICTÍCIAS (padrão no emulador)
```
- **Iniciar** mostra o aviso de localização e só então liga. **Pausar/Encerrar** param o envio e apagam a posição guardada.
- Envia no máx. 1 posição a cada 10 s; parado no lugar, renova o horário a cada 60 s.
- Ao abrir o app, se estava ativo, retoma; se a permissão sumiu, pausa e avisa.
- Ao sair da conta, pausa e apaga a posição.
- GPS real: veja `docs/plataformas.md` antes de usar `--dart-define=FAKE_LOCATION=false`.
- Dá para ver a posição chegando em tempo real na UI do emulador: http://localhost:4000 → Realtime Database → `locations/`.

---
## Passo 5 — Mapa (TomTom)
```bash
cp dart_defines.example.json dart_defines.json   # cole sua chave TomTom neste arquivo (o git ignora)
flutter pub get
flutter run --dart-define-from-file=dart_defines.json
```
- Aba **Mapa**: marcadores de quem compartilha com você (e o seu), com nome e "há X min".
  Verde = menos de 3 min; laranja = até 15 min; cinza = mais antiga. Toque no marcador para ver o horário exato.
- Só aparece quem te autorizou E está com status Ativo. Pausou/encerrou/removeu → some do mapa
  (a escuta tenta de novo a cada 6 s, então a pessoa volta sozinha ao retomar).
- Sem chave, o mapa mostra só os marcadores (sem fundo), com um aviso.
- A chave vai embutida no app: nunca a escreva no código nem a suba para o git.
- Cada tile baixado conta na franquia do TomTom; confira o consumo no painel deles.
- Teste: entre como Ana e inicie; entre como Bruno (outro emulador) e veja a Ana no mapa.

---
## Passo 6 — Aviso opcional de chegada em casa
Na aba **Compartilhar**: **Definir casa** (toque no mapa, escolha o raio de 50 a 500 m) e ligue **Avisar minha família quando eu chegar**.

Como funciona:
- A chegada é detectada no celular, com as posições que já são enviadas. Só vale com o compartilhamento **Ativo** e o aviso ligado.
- Para evitar alarmes falsos: a pessoa precisa ter sido vista fora (mais de 1,5x o raio), 2 posições seguidas dentro, precisão ≤ 150 m e intervalo mínimo de 20 min entre avisos. Abrir o app já em casa não dispara.
- O evento fica em `arrivals/{uid}` (só o último; apagado ao pausar/encerrar). Quem foi autorizado e está com o app ligado recebe uma notificação local "X chegou em casa".
- A localização da casa fica em `home_private/{uid}`: só o dono lê; familiares não veem o endereço.
- Limite atual: com o app **totalmente fechado** em quem recebe, não chega notificação. Isso exige push (FCM) enviado por um servidor — entra com o painel/API na Vercel.

Testar no emulador: Ana define a casa perto da rota fictícia (ou raio 300 m), liga o aviso e inicia. Bruno (autorizado) deve ver "Ana chegou em casa" quando ela passar pela casa. No modo teste o intervalo entre avisos é de 1 min.

---
## Passo 7 — Push e painel web
- Painel web em `../web` e API de push (`/api/notify-arrival`). Veja `../docs/deploy.md`.
- Push só liga com `API_BASE_URL` definida e `USE_EMULATOR=false` (projeto Firebase real). No emulador continua o aviso local com o app aberto.
- Pausar/encerrar pelo painel web também para o GPS do app (o app acompanha o status).

---
## Atalho: configurar Android/iOS automaticamente
Depois de `flutter create . --platforms=android,ios --org br.com.familia --project-name familia_localizacao`:
```bash
python3 scripts/setup_platforms.py     # permissões, minSdk 23, desugaring, Info.plist, Podfile (idempotente, faz .bak)
```
Faltam só os 2 cliques no Xcode (Push Notifications e Background Modes > Location updates). O script foi testado
contra modelos de arquivo (Groovy e KTS), não contra o seu projeto: confira o resultado com `git diff`.
