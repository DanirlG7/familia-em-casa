import { test, before, after, beforeEach } from "node:test";
import { initializeTestEnvironment, assertFails, assertSucceeds } from "@firebase/rules-unit-testing";
import { ref, get, set, remove, update } from "firebase/database";
import { readFileSync } from "node:fs";

let env;
before(async () => {
  env = await initializeTestEnvironment({
    projectId: "demo-familia-localizacao",
    database: { host: "127.0.0.1", port: 9000, rules: readFileSync("database.rules.json", "utf8") },
  });
});
after(() => env.cleanup());
beforeEach(async () => {
  await env.clearDatabase();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.database();
    await set(ref(db, "sharing/ana"), { status: "ativo", autorizados: { bruno: true }, nomes: { bruno: "Bruno" } });
    await set(ref(db, "locations/ana"), { lat: -15.6, lng: -56.09, ts: Date.now() });
  });
});

const dbOf = (uid) => (uid ? env.authenticatedContext(uid) : env.unauthenticatedContext()).database();

test("dono lê a própria posição", () => assertSucceeds(get(ref(dbOf("ana"), "locations/ana"))));
test("autorizado lê posição com status ativo", () => assertSucceeds(get(ref(dbOf("bruno"), "locations/ana"))));
test("não autorizado NÃO lê posição", () => assertFails(get(ref(dbOf("carla"), "locations/ana"))));
test("anônimo NÃO lê nada", () => assertFails(get(ref(dbOf(null), "locations/ana"))));

test("pausar corta a leitura do autorizado", async () => {
  await assertSucceeds(set(ref(dbOf("ana"), "sharing/ana/status"), "pausado"));
  await assertFails(get(ref(dbOf("bruno"), "locations/ana")));
});

test("remover autorizado corta o acesso", async () => {
  await assertSucceeds(remove(ref(dbOf("ana"), "sharing/ana/autorizados/bruno")));
  await assertFails(get(ref(dbOf("bruno"), "locations/ana")));
});

test("ninguém escreve posição de outra pessoa", () =>
  assertFails(set(ref(dbOf("bruno"), "locations/ana"), { lat: 0, lng: 0, ts: Date.now() })));

test("não grava posição quando pausado", async () => {
  await set(ref(dbOf("ana"), "sharing/ana/status"), "pausado");
  await assertFails(set(ref(dbOf("ana"), "locations/ana"), { lat: -15.6, lng: -56.09, ts: Date.now() }));
});

test("ao encerrar, o dono pode apagar a posição", async () => {
  await set(ref(dbOf("ana"), "sharing/ana/status"), "encerrado");
  await assertSucceeds(remove(ref(dbOf("ana"), "locations/ana")));
});

test("rejeita coordenadas inválidas e campos extras", async () => {
  await assertFails(set(ref(dbOf("ana"), "locations/ana"), { lat: 200, lng: 0, ts: Date.now() }));
  await assertFails(set(ref(dbOf("ana"), "locations/ana"), { lat: 0, lng: 0, ts: Date.now(), historico: [1] }));
});

test("autorizado não altera os compartilhamentos do dono", () =>
  assertFails(set(ref(dbOf("bruno"), "sharing/ana/autorizados/carla"), true)));

test("convite: criar, aceitar uma vez, bloquear fraude", async () => {
  const exp = Date.now() + 3600_000;
  await assertSucceeds(set(ref(dbOf("ana"), "invites/abc"), { de: "ana", expira: exp, usado: false }));
  await assertFails(set(ref(dbOf("bruno"), "invites/xyz"), { de: "ana", expira: exp, usado: false }));
  await assertFails(update(ref(dbOf("bruno"), "invites/abc"), { usado: true, aceitoPor: "carla" }));
  await assertSucceeds(update(ref(dbOf("bruno"), "invites/abc"), { usado: true, aceitoPor: "bruno" }));
  await assertFails(update(ref(dbOf("carla"), "invites/abc"), { usado: true, aceitoPor: "carla" }));
});

test("convite expirado não pode ser aceito", async () => {
  await env.withSecurityRulesDisabled((ctx) =>
    set(ref(ctx.database(), "invites/velho"), { de: "ana", expira: Date.now() - 1000, usado: false }));
  await assertFails(update(ref(dbOf("bruno"), "invites/velho"), { usado: true, aceitoPor: "bruno" }));
});

// ---------- Passo 3: convites e escolha de quem vê ----------
test("my_invites: só o dono lê e escreve", async () => {
  await assertSucceeds(set(ref(dbOf("ana"), "my_invites/ana/abc"), true));
  await assertFails(get(ref(dbOf("bruno"), "my_invites/ana")));
  await assertFails(set(ref(dbOf("bruno"), "my_invites/ana/xyz"), true));
});

test("aceitar convite com nome; não pode trocar quem convidou", async () => {
  const exp = Date.now() + 3600_000;
  await set(ref(dbOf("ana"), "invites/abc"), { de: "ana", deNome: "Ana", expira: exp, usado: false });
  await assertFails(update(ref(dbOf("bruno"), "invites/abc"), { usado: true, aceitoPor: "bruno", aceitoNome: "Bruno", deNome: "Falso" }));
  await assertSucceeds(update(ref(dbOf("bruno"), "invites/abc"), { usado: true, aceitoPor: "bruno", aceitoNome: "Bruno" }));
});

test("dono aprova pedido em uma única gravação e apaga o convite", async () => {
  await env.withSecurityRulesDisabled((ctx) =>
    set(ref(ctx.database(), "invites/abc"), { de: "ana", deNome: "Ana", expira: Date.now() + 3600_000, usado: true, aceitoPor: "carla", aceitoNome: "Carla" }));
  await assertSucceeds(update(ref(dbOf("ana")), {
    "sharing/ana/autorizados/carla": true,
    "sharing/ana/nomes/carla": "Carla",
    "shared_with_me/carla/ana": true,
    "invites/abc": null,
    "my_invites/ana/abc": null,
  }));
  await assertSucceeds(get(ref(dbOf("carla"), "locations/ana")));
});

test("autorizado pode parar de ver; outro não pode removê-lo", async () => {
  await assertFails(update(ref(dbOf("carla")), { "sharing/ana/autorizados/bruno": null }));
  await assertSucceeds(update(ref(dbOf("bruno")), {
    "sharing/ana/autorizados/bruno": null,
    "sharing/ana/nomes/bruno": null,
    "shared_with_me/bruno/ana": null,
  }));
  await assertFails(get(ref(dbOf("bruno"), "locations/ana")));
});

test("autorizado não consegue se autoadicionar nem escrever nomes", async () => {
  await assertFails(set(ref(dbOf("carla"), "sharing/ana/autorizados/carla"), true));
  await assertFails(set(ref(dbOf("bruno"), "sharing/ana/nomes/bruno"), "Outro"));
});

// ---------- Passo 4: iniciar / pausar / encerrar ----------
import { ServerValue } from "firebase/database";

test("posição com horário do servidor é aceita quando ativo", () =>
  assertSucceeds(set(ref(dbOf("ana"), "locations/ana"), { lat: -15.6, lng: -56.09, acc: 8, ts: ServerValue.TIMESTAMP })));

test("pausar: status + apagar posição numa gravação; depois não grava mais", async () => {
  await assertSucceeds(update(ref(dbOf("ana")), { "sharing/ana/status": "pausado", "locations/ana": null }));
  await assertFails(set(ref(dbOf("ana"), "locations/ana"), { lat: -15.6, lng: -56.09, ts: Date.now() }));
  await assertFails(get(ref(dbOf("bruno"), "locations/ana")));
});

test("retomar: volta a ativo e a gravar", async () => {
  await update(ref(dbOf("ana")), { "sharing/ana/status": "pausado", "locations/ana": null });
  await assertSucceeds(set(ref(dbOf("ana"), "sharing/ana/status"), "ativo"));
  await assertSucceeds(set(ref(dbOf("ana"), "locations/ana"), { lat: -15.6, lng: -56.09, ts: ServerValue.TIMESTAMP }));
});

test("ninguém muda o status de outra pessoa", () =>
  assertFails(set(ref(dbOf("bruno"), "sharing/ana/status"), "pausado")));

// ---------- Passo 6: casa privada e aviso de chegada ----------
const casa = { lat: -15.605, lng: -56.09, raio: 150 };
const habilitarAviso = () =>
  env.withSecurityRulesDisabled((ctx) =>
    set(ref(ctx.database(), "users/ana"), { nome: "Ana", avisoChegada: true }));
const evento = () => ({ ts: ServerValue.TIMESTAMP, nome: "Ana" });

test("casa é privada: nem autorizado lê ou escreve; raio é validado", async () => {
  await assertSucceeds(set(ref(dbOf("ana"), "home_private/ana"), casa));
  await assertSucceeds(get(ref(dbOf("ana"), "home_private/ana")));
  await assertFails(get(ref(dbOf("bruno"), "home_private/ana")));
  await assertFails(set(ref(dbOf("bruno"), "home_private/ana"), casa));
  await assertFails(set(ref(dbOf("ana"), "home_private/ana"), { ...casa, raio: 10 }));
});

test("a casa não pode mais ser gravada em users (seria visível aos autorizados)", () =>
  assertFails(set(ref(dbOf("ana"), "users/ana"), { nome: "Ana", casa })));

test("chegada: dono grava só com aviso ligado; outros nunca", async () => {
  await assertFails(set(ref(dbOf("ana"), "arrivals/ana"), evento())); // aviso desligado
  await habilitarAviso();
  await assertSucceeds(set(ref(dbOf("ana"), "arrivals/ana"), evento()));
  await assertFails(set(ref(dbOf("bruno"), "arrivals/ana"), evento()));
});

test("chegada: autorizado lê; não autorizado não", async () => {
  await habilitarAviso();
  await set(ref(dbOf("ana"), "arrivals/ana"), evento());
  await assertSucceeds(get(ref(dbOf("bruno"), "arrivals/ana")));
  await assertFails(get(ref(dbOf("carla"), "arrivals/ana")));
});

test("pausado: não grava nem expõe chegada; pausar apaga o evento", async () => {
  await habilitarAviso();
  await set(ref(dbOf("ana"), "arrivals/ana"), evento());
  await assertSucceeds(update(ref(dbOf("ana")), {
    "sharing/ana/status": "pausado", "locations/ana": null, "arrivals/ana": null,
  }));
  await assertFails(set(ref(dbOf("ana"), "arrivals/ana"), evento()));
  await assertFails(get(ref(dbOf("bruno"), "arrivals/ana")));
});

test("evento de chegada rejeita campos extras", async () => {
  await habilitarAviso();
  await assertFails(set(ref(dbOf("ana"), "arrivals/ana"), { ...evento(), lat: 1 }));
});

// ---------- Revisão: tokens de push e posição velha ----------
const tok = () => ({ token: "t".repeat(40), plataforma: "android", ts: Date.now() });

test("push_tokens: só o dono lê/escreve; validação do token", async () => {
  await assertSucceeds(set(ref(dbOf("bruno"), "push_tokens/bruno/k1"), tok()));
  await assertFails(get(ref(dbOf("ana"), "push_tokens/bruno")));
  await assertFails(set(ref(dbOf("ana"), "push_tokens/bruno/k2"), tok()));
  await assertFails(set(ref(dbOf("bruno"), "push_tokens/bruno/k3"), { token: "curto", ts: 1 }));
});

test("arrivals_push é só do servidor", async () => {
  await assertFails(set(ref(dbOf("ana"), "arrivals_push/ana"), { lastTs: 1, sentAt: 1 }));
  await assertFails(get(ref(dbOf("ana"), "arrivals_push/ana")));
});

test("posição com mais de 6 h não é lida por autorizados (dono ainda lê)", async () => {
  await env.withSecurityRulesDisabled((ctx) =>
    set(ref(ctx.database(), "locations/ana"), { lat: -15.6, lng: -56.09, ts: Date.now() - 7 * 3600_000 }));
  await assertFails(get(ref(dbOf("bruno"), "locations/ana")));
  await assertSucceeds(get(ref(dbOf("ana"), "locations/ana")));
});

test("sem posição gravada, autorizado ativo lê null sem erro", async () => {
  await env.withSecurityRulesDisabled((ctx) => remove(ref(ctx.database(), "locations/ana")));
  await assertSucceeds(get(ref(dbOf("bruno"), "locations/ana")));
});
