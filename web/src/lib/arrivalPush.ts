/** Decide se o servidor deve enviar o push de "chegou em casa". Função pura (testável). */
export const MAX_AGE_MS = 2 * 60_000; // o evento precisa ser recente
export const COOLDOWN_MS = 10 * 60_000; // no máx. 1 push a cada 10 min por pessoa

export interface PushInput {
  status: unknown;
  aviso: unknown;
  arrival: { ts: number; nome: string } | null;
  nowMs: number;
  lastPushTs: number | null;
  lastSentAtMs: number | null;
}

export type Decision =
  | { ok: true }
  | { ok: false; reason: "inativo" | "aviso-desligado" | "sem-evento" | "evento-antigo" | "ja-enviado" | "cooldown" };

export function decidirPush(i: PushInput): Decision {
  if (i.status !== "ativo") return { ok: false, reason: "inativo" };
  if (i.aviso !== true) return { ok: false, reason: "aviso-desligado" };
  if (!i.arrival) return { ok: false, reason: "sem-evento" };
  if (i.nowMs - i.arrival.ts > MAX_AGE_MS) return { ok: false, reason: "evento-antigo" };
  if (i.lastPushTs === i.arrival.ts) return { ok: false, reason: "ja-enviado" };
  if (i.lastSentAtMs !== null && i.nowMs - i.lastSentAtMs < COOLDOWN_MS) return { ok: false, reason: "cooldown" };
  return { ok: true };
}

export function parseArrival(v: unknown): { ts: number; nome: string } | null {
  if (!v || typeof v !== "object") return null;
  const o = v as Record<string, unknown>;
  if (typeof o.ts !== "number" || typeof o.nome !== "string") return null;
  return { ts: o.ts, nome: o.nome.slice(0, 60) };
}
