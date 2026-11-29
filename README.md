# 🏠 Família em Casa (`familia-localizacao`)

Aplicativo mobile (**Flutter** para Android e iOS), banco em tempo real com regras de segurança (**Firebase Authentication + Realtime Database + Cloud Messaging**) e painel web (**Next.js + TypeScript na Vercel**) para compartilhamento privado de localização entre familiares adultos, com foco em **consentimento explícito e privacidade**.

---

## ✨ Principais Funcionalidades e Regras de Privacidade

- **Consentimento explícito (18+):** toda conta nasce com o compartilhamento `encerrado`. A localização só é enviada quando a própria pessoa toca em **Iniciar**.
- **Sem histórico de rotas:** o banco guarda **somente a posição atual** (`locations/{uid}`). Ao tocar em **Pausar** ou **Encerrar** (ou ao sair da conta), a posição é apagada na mesma gravação atômica.
- **Proteção contra posição esquecida:** as regras do Realtime Database bloqueiam automaticamente a leitura por terceiros se o timestamp (`ts`) da última posição tiver mais de **6 horas**.
- **Convites em 2 etapas sob controle do dono:**
  1. Quem quer compartilhar gera um código único de **10 caracteres** (`ABCDE-FGHJK`, válido por 48 h).
  2. O familiar digita o código em **Tenho um código** (isso apenas registra o pedido).
  3. O dono do convite vê o pedido e decide tocar em **Permitir** ou **Recusar**.
  4. O dono pode remover qualquer pessoa a qualquer momento, e o convidado também pode **Parar de ver** quando quiser.
- **Mapa em tempo real com indicador de frescor:**
  - 🟢 **Verde (`recente`):** atualizada há menos de 3 min (`agora` / `há X min`).
  - 🟠 **Laranja (`atrasada`):** entre 3 e 15 min.
  - ⚪ **Cinza (`antiga`):** mais de 15 min.
- **Aviso opcional de chegada em casa (Local + Push FCM):**
  - As coordenadas e o raio (50 a 500 m) da casa ficam em `home_private/{uid}` — **somente o próprio dono** tem permissão de leitura e escrita (familiares nunca veem o endereço da casa).
  - A chegada é detectada no aparelho com histerese (precisa ter sido visto fora a `> 1,5x` o raio, seguido de 2 pontos consecutivos dentro do raio com precisão `≤ 150 m` e *cooldown* entre avisos).
  - Envia notificação local com o app aberto e **Push FCM** (via rota `POST /api/notify-arrival` na Vercel) para avisar familiares autorizados mesmo com o app fechado.
- **Painel Administrativo Completo e Monitor Mobile (v1.2.0):**
  - **Na Web (`/admin`):**
    - 👥 **Contas do Aplicativo:** Gestão de membros, status em tempo real, vínculos aprovados e alertas de cancelamento.
    - 🔗 **Auditoria de Vínculos:** Registro histórico detalhado de quem conectou ou cancelou o vínculo com quem (data, hora, autor e motivo).
    - 👁️ **Log de Visualizações ("Quem Viu Quem"):** Auditoria com horário exato e dispositivo sempre que um familiar abrir a localização de outro.
    - 🗺️ **Central no Mapa:** Mapa global ao vivo com todos os membros autorizados.
  - **No Celular (Mobile Admin):**
    - Aba exclusiva **Admin** (ativada dinamicamente para administradores).
    - Resumo ágil com métricas, alertas rápidos de cancelamento, feed das últimas visualizações e atalho para o painel web.

---

## 📁 Estrutura do Repositório

```text
familia-localizacao/
├── firebase/                  # Regras do Realtime Database, emulador, seed e testes
│   ├── database.rules.json    # Regras de segurança e validação de schema
│   ├── firebase.json          # Configuração de portas dos emuladores (Auth 9099, DB 9000, UI 4000)
│   ├── scripts/seed.mjs       # Popula o emulador com Ana, Bruno e Carla (rota fictícia em Cuiabá)
│   └── tests/                 # Testes automatizados das regras de segurança
├── mobile/                    # Aplicativo Flutter (Android & iOS)
│   ├── lib/
│   │   ├── core/              # Configuração Firebase, TomTom, notificações locais e Push FCM
│   │   ├── features/
│   │   │   ├── auth/          # Login, cadastro (18+) e recuperação de senha
│   │   │   ├── home/          # Tela principal com as 3 abas (Mapa, Compartilhar, Comigo)
│   │   │   ├── home_alert/    # Detector de chegada (Haversine + histerese) e tela Minha Casa
│   │   │   ├── location/      # GPS real (Geolocator foreground service) e rota fictícia
│   │   │   ├── map/           # Mapa FlutterMap + TomTom e cálculo de frescor
│   │   │   └── sharing/       # Convites de 10 caracteres, aprovação e revogação
│   └── test/                  # 21 testes unitários Dart/Flutter
├── web/                       # Painel Web Next.js + TypeScript (deploy na Vercel)
│   └── src/
│       ├── app/               # Rotas: /login, /dashboard, /settings, /admin, /privacidade e /api/*
│       ├── components/        # Shell de navegação e MapView (Leaflet + TomTom)
│       └── lib/               # Cliente Firebase, Admin SDK, validação de push e testes Vitest
└── docs/                      # Guias de configuração nativa, privacidade, revisão e deploy
    ├── deploy.md              # Passo a passo para Firebase real, Vercel e Push FCM
    ├── plataformas.md         # Permissões Android (AndroidManifest/Gradle) e iOS (Info.plist)
    ├── privacidade.md         # Resumo de privacidade para a família
    └── REVISAO.md             # Histórico de revisão técnica e correções aplicadas
```

---

## 🚀 Como Rodar Localmente (Modo Teste / Emulador)

No modo de desenvolvimento você não precisa de conta na nuvem nem de GPS real: o emulador cria 3 usuários de teste (`ana@teste.local`, `bruno@teste.local`, `carla@teste.local` com senha `teste123`) circulando em uma rota fictícia em Cuiabá-MT.

### 1. Subir os emuladores do Firebase e popular dados de teste

```bash
cd firebase
npm install
npm run emulators      # Terminal 1: Auth (9099), Realtime Database (9000), UI (http://localhost:4000)
npm run seed           # Terminal 2: cria Ana (ativa), Bruno e Carla (pausada)
npm run test:rules     # Executa a suíte de testes das regras de segurança
```

### 2. Rodar o Painel Web (Next.js)

```bash
cd web
npm install
cp .env.example .env.local
npm test               # Executa os 12 testes unitários (Vitest)
npm run dev            # Abre em http://localhost:3000
```

### 3. Rodar o Aplicativo Flutter

```bash
cd mobile
flutter pub get
flutter test           # Executa os 21 testes unitários do app
flutter run --dart-define=USE_EMULATOR=true
```

---

## 📦 Build de Produção (Android APK + Vercel + Firebase Real)

### Gerar o APK Android conectado à produção

1. Crie o arquivo `mobile/dart_defines.json` (ignorado pelo Git) a partir de `mobile/dart_defines.example.json`:
   ```json
   {
     "USE_EMULATOR": false,
     "API_BASE_URL": "https://project-t0anb.vercel.app",
     "TOMTOM_KEY": "SUA_CHAVE_TOMTOM"
   }
   ```
2. Compile o APK em modo **Release** (AOT nativo):
   ```bash
   cd mobile
   flutter build apk --release --dart-define-from-file=dart_defines.json
   ```
   O instalador será gerado em `mobile/build/app/outputs/flutter-apk/app-release.apk`.

### Atualizar as Regras do Banco e o Painel na Vercel

```bash
# Publicar regras do Realtime Database no Firebase:
cd firebase
npx firebase deploy --only database

# Publicar atualizações do painel web na Vercel:
cd ../web
npx vercel --prod
```

---

## 🧪 Resumo dos Testes Automatizados

| Camada | Comando | Cobertura |
|---|---|---|
| **Firebase Rules** | `cd firebase && npm run test:rules` | Leitura/escrita por dono e autorizados, bloqueio ao pausar, expiração de 6 h, convites únicos, isolamento de `home_private` e `push_tokens` |
| **App Flutter** | `cd mobile && flutter test` | Validação de formulários, geração/normalização de códigos de convite, cálculo de frescor, rota fictícia e detector de chegada com histerese/cooldown |
| **Painel Web / API** | `cd web && npm test && npm run typecheck` | Regras de decisão de envio de push (`decidirPush`), *cooldown* de 10 min, parse de eventos e tipagem TypeScript |
