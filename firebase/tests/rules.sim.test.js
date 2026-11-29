// Verificação das regras SEM emulador, com o simulador "targaryen" (só precisa de Node).
// Não substitui os testes do emulador oficial (rules.test.js); serve para pegar erros de lógica rápido.
//   npm run test:rules:sim
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import targaryen from "targaryen";

const rules = JSON.parse(readFileSync(new URL("../database.rules.json", import.meta.url), "utf8"));
const NOW = 1_800_000_000_000;
const SV = { ".sv": "timestamp" };

const auth = (uid) => (uid ? { uid } : targaryen.users.unauthenticated);
const base = (over = {}) => ({
  users: { ana: { nome: "Ana", avisoChegada: true }, bruno: { nome: "Bruno" }, carla: { nome: "Carla" } },
  sharing: { ana: { status: "ativo", autorizados: { bruno: true }, nomes: { bruno: "Bruno" } } },
  locations: { ana: { lat: -15.6, lng: -56.09, ts: NOW - 1000 } },
  ...over,
});
const db = (data = base()) => targaryen.database(rules, data, NOW);

const R = (d, uid, path) => d.as(auth(uid)).read(path, NOW).allowed;
const W = (d, uid, path, v) => d.as(auth(uid)).write(path, v, null, NOW).allowed;
const U = (d, uid, patch) => d.as(auth(uid)).update("/", patch, NOW).allowed;
const yes = (v, msg) => assert.equal(v, true, msg);
const no = (v, msg) => assert.equal(v, false, msg);

test("leitura da posição: dono, autorizado, outros", () => {
  yes(R(db(), "ana", "/locations/ana"));
  yes(R(db(), "bruno", "/locations/ana"));
  no(R(db(), "carla", "/locations/ana"));
  no(R(db(), null, "/locations/ana"));
});

test("pausado ou removido: autorizado não lê", () => {
  no(R(db(base({ sharing: { ana: { status: "pausado", autorizados: { bruno: true } } } })), "bruno", "/locations/ana"));
  no(R(db(base({ sharing: { ana: { status: "ativo" } } })), "bruno", "/locations/ana"));
});

test("posição com mais de 6 h: autorizado não lê, dono lê; sem dado não dá erro", () => {
  const velha = base({ locations: { ana: { lat: 1, lng: 2, ts: NOW - 7 * 3600_000 } } });
  no(R(db(velha), "bruno", "/locations/ana"));
  yes(R(db(velha), "ana", "/locations/ana"));
  yes(R(db(base({ locations: {} })), "bruno", "/locations/ana"));
});

test("gravar posição: só o dono, só ativo, validada", () => {
  const ok = { lat: -15.6, lng: -56.09, acc: 8, ts: SV };
  yes(W(db(), "ana", "/locations/ana", ok));
  no(W(db(), "bruno", "/locations/ana", ok));
  no(W(db(base({ sharing: { ana: { status: "pausado" } } })), "ana", "/locations/ana", ok));
  no(W(db(), "ana", "/locations/ana", { ...ok, lat: 200 }));
  no(W(db(), "ana", "/locations/ana", { ...ok, historico: [1] }));
  no(W(db(), "ana", "/locations/ana", { lat: 1, lng: 1, ts: NOW + 10 * 60_000 }));
});

test("pausar/encerrar: status + apagar posição numa gravação; depois não grava", () => {
  yes(U(db(), "ana", { "sharing/ana/status": "pausado", "locations/ana": null, "arrivals/ana": null }));
  no(U(db(), "bruno", { "sharing/ana/status": "pausado" }));
  no(W(db(), "ana", "/sharing/ana/status", "qualquer"));
});

test("autorizados: dono gerencia; viewer só sai; ninguém se autoadiciona", () => {
  no(W(db(), "carla", "/sharing/ana/autorizados/carla", true));
  no(W(db(), "bruno", "/sharing/ana/autorizados/carla", true));
  yes(U(db(), "bruno", { "sharing/ana/autorizados/bruno": null, "sharing/ana/nomes/bruno": null, "shared_with_me/bruno/ana": null }));
  no(U(db(), "carla", { "sharing/ana/autorizados/bruno": null }));
  yes(U(db(), "ana", { "sharing/ana/autorizados/bruno": null, "sharing/ana/nomes/bruno": null, "shared_with_me/bruno/ana": null }));
  no(W(db(), "bruno", "/sharing/ana/nomes/bruno", "Outro"));
});

test("convites: criar, aceitar, fraudes", () => {
  const exp = NOW + 3600_000;
  const inv = { de: "ana", deNome: "Ana", expira: exp, usado: false };
  yes(W(db(), "ana", "/invites/abc", inv));
  no(W(db(), "bruno", "/invites/xyz", inv)); // em nome de outro
  const comConvite = db(base({ invites: { abc: inv } }));
  yes(U(comConvite, "bruno", { "invites/abc/usado": true, "invites/abc/aceitoPor": "bruno", "invites/abc/aceitoNome": "Bruno" }));
  no(U(comConvite, "bruno", { "invites/abc/usado": true, "invites/abc/aceitoPor": "carla", "invites/abc/aceitoNome": "Carla" }));
  no(U(comConvite, "bruno", { "invites/abc/usado": true, "invites/abc/aceitoPor": "bruno", "invites/abc/deNome": "Falso" }));
  no(U(comConvite, "bruno", { "invites/abc/usado": true, "invites/abc/aceitoPor": "bruno", "invites/abc/expira": exp + 999999 }));
  const usado = db(base({ invites: { abc: { ...inv, usado: true, aceitoPor: "bruno", aceitoNome: "Bruno" } } }));
  no(U(usado, "carla", { "invites/abc/usado": true, "invites/abc/aceitoPor": "carla", "invites/abc/aceitoNome": "Carla" }));
  const velho = db(base({ invites: { abc: { ...inv, expira: NOW - 1000 } } }));
  no(U(velho, "bruno", { "invites/abc/usado": true, "invites/abc/aceitoPor": "bruno", "invites/abc/aceitoNome": "Bruno" }));
  // O dono pode mexer no próprio convite (inclusive marcá-lo): inofensivo, ele só afeta a si mesmo.
  yes(U(comConvite, "ana", { "invites/abc/usado": true, "invites/abc/aceitoPor": "ana", "invites/abc/aceitoNome": "Ana" }));
});

test("aprovação do dono em uma gravação libera a leitura", () => {
  const d = db(base({ invites: { abc: { de: "ana", deNome: "Ana", expira: NOW + 1000, usado: true, aceitoPor: "carla", aceitoNome: "Carla" } } }));
  const patch = {
    "sharing/ana/autorizados/carla": true,
    "sharing/ana/nomes/carla": "Carla",
    "shared_with_me/carla/ana": true,
    "invites/abc": null,
    "my_invites/ana/abc": null,
  };
  yes(U(d, "ana", patch));
  no(U(d, "carla", patch)); // o convidado não se aprova sozinho
  yes(R(d.with({ data: { ...base(), sharing: { ana: { status: "ativo", autorizados: { bruno: true, carla: true } } } } }), "carla", "/locations/ana"));
});

test("my_invites e shared_with_me", () => {
  yes(W(db(), "ana", "/my_invites/ana/abc", true));
  no(R(db(), "bruno", "/my_invites/ana"));
  no(W(db(), "bruno", "/my_invites/ana/abc", true));
  no(R(db(), "carla", "/shared_with_me/bruno"));
  yes(R(db(), "bruno", "/shared_with_me/bruno"));
});

test("users: autorizado lê; outros não; casa não pode ficar em users", () => {
  yes(R(db(), "bruno", "/users/ana"));
  no(R(db(), "carla", "/users/ana"));
  no(W(db(), "ana", "/users/ana", { nome: "Ana", casa: { lat: 1, lng: 1, raio: 100 } }));
  no(W(db(), "bruno", "/users/ana/nome", "Hack"));
});

test("casa privada", () => {
  const casa = { lat: -15.6, lng: -56.09, raio: 150 };
  yes(W(db(), "ana", "/home_private/ana", casa));
  yes(R(db(base({ home_private: { ana: casa } })), "ana", "/home_private/ana"));
  no(R(db(base({ home_private: { ana: casa } })), "bruno", "/home_private/ana"));
  no(W(db(), "bruno", "/home_private/ana", casa));
  no(W(db(), "ana", "/home_private/ana", { ...casa, raio: 10 }));
});

test("chegada: aviso ligado, só dono grava, autorizado lê, pausa apaga", () => {
  const ev = { ts: SV, nome: "Ana" };
  yes(W(db(), "ana", "/arrivals/ana", ev));
  no(W(db(), "bruno", "/arrivals/ana", ev));
  no(W(db(base({ users: { ana: { nome: "Ana" } } })), "ana", "/arrivals/ana", ev)); // aviso desligado
  no(W(db(base({ sharing: { ana: { status: "pausado" } } })), "ana", "/arrivals/ana", ev));
  no(W(db(), "ana", "/arrivals/ana", { ...ev, lat: 1 }));
  const com = db(base({ arrivals: { ana: { ts: NOW - 1000, nome: "Ana" } } }));
  yes(R(com, "bruno", "/arrivals/ana"));
  no(R(com, "carla", "/arrivals/ana"));
  no(R(db(base({ arrivals: { ana: { ts: 1, nome: "Ana" } }, sharing: { ana: { status: "pausado", autorizados: { bruno: true } } } })), "bruno", "/arrivals/ana"));
});

test("push_tokens do dono; arrivals_push só do servidor", () => {
  const tok = { token: "t".repeat(40), plataforma: "android", ts: SV };
  yes(W(db(), "bruno", "/push_tokens/bruno/k1", tok));
  no(W(db(), "ana", "/push_tokens/bruno/k1", tok));
  no(R(db(base({ push_tokens: { bruno: { k1: { token: "t".repeat(40), ts: 1 } } } })), "ana", "/push_tokens/bruno"));
  no(W(db(), "bruno", "/push_tokens/bruno/k2", { token: "curto", ts: SV }));
  no(W(db(), "ana", "/arrivals_push/ana", { lastTs: 1, sentAt: 1 }));
  no(R(db(), "ana", "/arrivals_push/ana"));
});

test("raiz fechada: ninguém lê o banco inteiro nem lista convites", () => {
  no(R(db(), "ana", "/"));
  no(R(db(), "ana", "/invites"));
  no(R(db(), "ana", "/locations"));
});

test("auditoria: clientes não leem diretamente; só gravam seus próprios eventos", () => {
  no(R(db(), "ana", "/audit_connections"));
  no(R(db(), "ana", "/audit_views"));

  yes(W(db(), "ana", "/audit_connections/ev1", {
    tipo: "cancelamento",
    autor: "ana",
    canceladoPor: "ana",
    ts: NOW,
  }));
  no(W(db(), "bruno", "/audit_connections/ev2", {
    tipo: "cancelamento",
    autor: "ana",
    canceladoPor: "ana",
    ts: NOW,
  }));

  yes(W(db(), "ana", "/audit_views/v1", {
    viewerUid: "ana",
    targetUid: "bruno",
    ts: NOW,
  }));
  no(W(db(), "bruno", "/audit_views/v2", {
    viewerUid: "ana",
    targetUid: "bruno",
    ts: NOW,
  }));
});
