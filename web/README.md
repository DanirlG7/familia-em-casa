# Painel web (Next.js + TypeScript, Vercel)

- `/dashboard`: mapa em tempo real das pessoas que compartilham com você (usa o SEU login; as regras do banco decidem o que aparece).
- `/settings`: status do seu compartilhamento; pausar/encerrar remotamente; remover quem te vê.
- `/admin`: contas e estado do compartilhamento (NÃO mostra posições). Só para uids em `ADMIN_UIDS`.
- `POST /api/notify-arrival`: usada pelo app para enviar o push de chegada (valida o token e confere o banco).

```bash
npm install
npm run dev        # http://localhost:3000, contra os emuladores (.env.local)
npm test           # 12 testes
npm run typecheck && npm run build
```
Variáveis: veja `.env.example`. Deploy: `../docs/deploy.md`.
