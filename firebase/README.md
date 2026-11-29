# Passo 1 — Firebase (regras + emulador)

## Pré-requisitos
- Node.js 20+ e Java 11+ (o emulador do Realtime Database usa Java)

## Uso
```bash
cd firebase
npm install
npm run emulators      # terminal 1: Auth (9099), Database (9000), UI (http://localhost:4000)
npm run seed           # terminal 2: cria Ana, Bruno e Carla fictícios
npm run test:rules     # roda os testes das regras de segurança
```
O projeto `demo-familia-localizacao` é local: não precisa de conta nem de cartão e
nada vai para a nuvem. Só crie o projeto real no console do Firebase depois que os
testes passarem.

## Fluxo de dados
- `sharing/{dono}`: status (`ativo|pausado|encerrado`) e `autorizados` (quem pode ver).
- `locations/{dono}`: SOMENTE a posição atual (lat, lng, ts, acc). Sem histórico.
- `shared_with_me/{viewer}/{dono}`: índice para o viewer saber quais mapas abrir.
- `invites/{codigo}`: convite único; o convidado só marca `usado`+`aceitoPor`;
  quem decide compartilhar é sempre o dono (adiciona em `autorizados`).

## Observações
- O Admin SDK (painel Next.js) ignora estas regras. Por isso o painel deve ler
  apenas o que a política de privacidade informar.
- Pausar ou remover alguém bloqueia a leitura imediatamente; o app deve também
  apagar `locations/{uid}` ao encerrar.

## Verificação rápida das regras (sem emulador)
```bash
npm run test:rules:sim   # 14 testes com o simulador "targaryen" (só Node)
```
Útil para pegar erro de lógica. A referência continua sendo `npm run test:rules` (emulador oficial).
