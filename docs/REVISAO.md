# Revisão do projeto — o que foi encontrado e corrigido

1. **Painel web não existia** (a criação falhou sem aviso). Criado, com typecheck, 12 testes e `next build` passando.
2. **Push de chegada com app fechado** não estava ligado: agora o app registra o token, o servidor valida e envia (FCM).
3. `npm run test:rules` passava um diretório ao `node --test` (quebra no Node 22): agora aponta para o arquivo.
4. **Posição esquecida**: se o app fosse fechado à força, a última posição ficava legível por tempo indefinido. As regras agora bloqueiam a leitura por outras pessoas depois de 6 h.
5. Ao **abrir o app** com o compartilhamento ativo, o app podia abrir o pedido de permissão de localização sem o usuário pedir: agora não pede, só pausa e avisa.
6. **Pausar pelo painel web** deixava o app tentando enviar (e falhando): agora o app acompanha o status e para.
7. **Conta sem perfil** (queda de rede logo após o cadastro): agora o app repara o perfil ao abrir.
8. `.gitignore`: `.env*` escondia `.env.example`; faltavam `.next/`, `.vercel/`, `.dart_tool/`.
9. Regras: `push_tokens` (só o dono) e `arrivals_push` (só o servidor), com testes.

## Não verificado aqui (sem Flutter/emulador no ambiente)
Compilação do app Flutter, execução do emulador do Firebase e envio real de push. Os testes Dart e das regras estão escritos, mas não foram executados.

## Pontos em aberto (decisões suas)
- iPhone em segundo plano com o app encerrado pelo sistema exige permissão "Sempre" (fase futura).
- Chave do TomTom aparece no app e no painel; restrinja por domínio/aplicativo se possível.
- Histórico de posições continua fora do escopo, como combinado.

## Verificação feita depois (segunda rodada)
- **Regras do banco:** 14 cenários rodados no simulador `targaryen` (passam). Para provar que os testes enxergam falhas,
  quebrei as regras de 3 formas de propósito (ler sem status ativo, aceitar convite expirado, abrir a casa a autorizados):
  cada quebra reprovou exatamente 1 teste. Isto NÃO é o emulador oficial do Firebase.
- **Painel web:** typecheck, 12 testes e `next build` passando.
- **Script de plataformas (`mobile/scripts/setup_platforms.py`):** testado em modelos sintéticos Groovy/KTS e é idempotente.
- **Ainda sem verificação aqui:** compilação do Flutter, emulador oficial do Firebase, push real.
