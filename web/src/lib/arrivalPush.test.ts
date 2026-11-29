import { describe, expect, it } from "vitest";
import { COOLDOWN_MS, MAX_AGE_MS, decidirPush, parseArrival } from "./arrivalPush";
import { nivel, relativo } from "./freshness";

const now = 1_000_000_000_000;
const base = {
  status: "ativo",
  aviso: true,
  arrival: { ts: now - 5_000, nome: "Ana" },
  nowMs: now,
  lastPushTs: null,
  lastSentAtMs: null,
};

describe("decidirPush", () => {
  it("envia quando tudo confere", () => expect(decidirPush(base)).toEqual({ ok: true }));
  it("bloqueia se não está ativo", () => expect(decidirPush({ ...base, status: "pausado" })).toEqual({ ok: false, reason: "inativo" }));
  it("bloqueia se o aviso está desligado", () => expect(decidirPush({ ...base, aviso: false })).toEqual({ ok: false, reason: "aviso-desligado" }));
  it("bloqueia sem evento", () => expect(decidirPush({ ...base, arrival: null })).toEqual({ ok: false, reason: "sem-evento" }));
  it("bloqueia evento antigo", () =>
    expect(decidirPush({ ...base, arrival: { ts: now - MAX_AGE_MS - 1, nome: "Ana" } })).toEqual({ ok: false, reason: "evento-antigo" }));
  it("não repete o mesmo evento", () =>
    expect(decidirPush({ ...base, lastPushTs: base.arrival.ts })).toEqual({ ok: false, reason: "ja-enviado" }));
  it("respeita o intervalo mínimo", () =>
    expect(decidirPush({ ...base, lastPushTs: 1, lastSentAtMs: now - COOLDOWN_MS + 1000 })).toEqual({ ok: false, reason: "cooldown" }));
  it("libera depois do intervalo", () =>
    expect(decidirPush({ ...base, lastPushTs: 1, lastSentAtMs: now - COOLDOWN_MS - 1 })).toEqual({ ok: true }));
});

describe("parseArrival", () => {
  it("aceita evento válido e corta nomes longos", () => {
    expect(parseArrival({ ts: 1, nome: "a".repeat(100) })?.nome.length).toBe(60);
  });
  it("rejeita lixo", () => {
    expect(parseArrival(null)).toBeNull();
    expect(parseArrival({ ts: "1", nome: "x" })).toBeNull();
  });
});

describe("freshness", () => {
  it("relativo", () => {
    expect(relativo(-1)).toBe("agora");
    expect(relativo(89_000)).toBe("agora");
    expect(relativo(90_000)).toBe("há 1 min");
    expect(relativo(3_600_000)).toBe("há 1 h");
    expect(relativo(86_400_000)).toBe("há 1 d");
  });
  it("nivel", () => {
    expect(nivel(60_000)).toBe("recente");
    expect(nivel(5 * 60_000)).toBe("atrasada");
    expect(nivel(20 * 60_000)).toBe("antiga");
  });
});
