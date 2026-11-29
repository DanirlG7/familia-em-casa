# Do teste local ao projeto real

## 0. Antes de tudo
- `firebase/`: `npm install` → `npm run emulators` → `npm run seed` → `npm run test:rules`.
- `web/`: `npm install` → `npm test` → `npm run dev` (usa os emuladores; login `ana@teste.local` / `teste123`; `/admin` abre para o uid `ana`).
- `mobile/`: `flutter test` → `flutter run --dart-define-from-file=dart_defines.json`.

## 1. Projeto Firebase real (plano Spark)
1. Console do Firebase → criar projeto. Ativar **Authentication → E-mail/senha**.
2. Criar o **Realtime Database** (região mais próxima disponível) e anotar a URL.
3. Em `firebase/.firebaserc`, trocar `demo-familia-localizacao` pelo ID do projeto; publicar as regras:
   `npx firebase deploy --only database`.
4. **Conta de serviço** (Configurações do projeto → Contas de serviço → Gerar chave). NUNCA colocar no git.
   Converter para base64: `base64 -w0 serviceAccount.json`.
5. App: `flutterfire configure` (gera `firebase_options.dart` e os arquivos nativos) e trocar `Firebase.initializeApp()`
   em `mobile/lib/core/firebase_config.dart` por `DefaultFirebaseOptions.currentPlatform`.

## 2. Vercel (plano Hobby: uso pessoal/não comercial)
1. Importar o repositório e definir **Root Directory = `web`**.
2. Variáveis de ambiente (Production):
   - `NEXT_PUBLIC_FIREBASE_API_KEY`, `NEXT_PUBLIC_FIREBASE_AUTH_DOMAIN`, `NEXT_PUBLIC_FIREBASE_DATABASE_URL`,
     `NEXT_PUBLIC_FIREBASE_PROJECT_ID`, `NEXT_PUBLIC_FIREBASE_APP_ID`, `NEXT_PUBLIC_TOMTOM_KEY`
   - `NEXT_PUBLIC_USE_EMULATOR=false`
   - `FIREBASE_SERVICE_ACCOUNT_BASE64`, `FIREBASE_DATABASE_URL`, `ADMIN_UIDS` (uid da conta administradora)
   - NÃO definir `FIREBASE_DATABASE_EMULATOR_HOST` em produção.
3. Em Authentication → Configurações → Domínios autorizados, adicionar o domínio `*.vercel.app` do projeto.
4. Restringir a chave do TomTom ao domínio do painel, se o painel do TomTom permitir.

## 3. Push (aviso de chegada com o app fechado)
- No `mobile/dart_defines.json` trocar `USE_EMULATOR` para `false` e acrescentar `"API_BASE_URL": "https://SEU-PROJETO.vercel.app"`.
- **Android:** o `google-services.json` vem do `flutterfire configure`; o FCM é gratuito.
- **iPhone:** exige chave APNs (conta Apple Developer paga) enviada no Firebase → Cloud Messaging; sem ela só Android recebe push.
- O servidor só envia se o compartilhamento está ativo, o aviso está ligado e o evento é recente (2 min), no máx. 1 push por pessoa a cada 10 min.

## 4. Conferir antes de usar com a família
- Regras publicadas e testes passando.
- Teste com 2 contas reais e posições fictícias; depois GPS real (veja `docs/plataformas.md`).
- Painel `/admin` abre só para o seu uid e NÃO exibe posições.
- Franquias gratuitas mudam: confira consumo no Firebase, Vercel e TomTom nas primeiras semanas.
