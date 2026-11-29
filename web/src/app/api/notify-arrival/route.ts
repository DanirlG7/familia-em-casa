import { NextResponse } from "next/server";
import { decidirPush, parseArrival } from "@/lib/arrivalPush";
import { adminDb, adminMessaging } from "@/lib/firebaseAdmin";
import { verifyRequest } from "@/lib/serverAuth";

export const dynamic = "force-dynamic";
export const runtime = "nodejs";

const INVALID_TOKEN_CODES = new Set([
  "messaging/registration-token-not-registered",
  "messaging/invalid-registration-token",
  "messaging/invalid-argument",
]);

/**
 * O celular de quem chegou chama esta rota logo após gravar arrivals/{uid}.
 * O servidor NÃO confia no corpo da requisição: confere no banco se o
 * compartilhamento está ativo, se o aviso está ligado e se o evento é recente,
 * e só então envia o push às pessoas autorizadas.
 */
export async function POST(req: Request) {
  const caller = await verifyRequest(req);
  if (!caller) return NextResponse.json({ error: "unauthorized" }, { status: 401 });
  const uid = caller.uid;
  const db = adminDb();

  const [sharingS, avisoS, arrivalS, lastS] = await Promise.all([
    db.ref(`sharing/${uid}`).get(),
    db.ref(`users/${uid}/avisoChegada`).get(),
    db.ref(`arrivals/${uid}`).get(),
    db.ref(`arrivals_push/${uid}`).get(),
  ]);

  const sharing = (sharingS.val() ?? {}) as { status?: unknown; autorizados?: Record<string, unknown> };
  const arrival = parseArrival(arrivalS.val());
  const last = (lastS.val() ?? null) as { lastTs?: number; sentAt?: number } | null;
  const nowMs = Date.now();

  const decision = decidirPush({
    status: sharing.status,
    aviso: avisoS.val(),
    arrival,
    nowMs,
    lastPushTs: last?.lastTs ?? null,
    lastSentAtMs: last?.sentAt ?? null,
  });
  if (!decision.ok || !arrival) {
    return NextResponse.json({ sent: 0, reason: decision.ok ? "sem-evento" : decision.reason });
  }

  // Reserva o envio de forma atômica: chamadas simultâneas não duplicam o push.
  const claim = await db.ref(`arrivals_push/${uid}`).transaction((cur: { lastTs?: number } | null) => {
    if (cur?.lastTs === arrival.ts) return; // aborta
    return { lastTs: arrival.ts, sentAt: nowMs };
  });
  if (!claim.committed) return NextResponse.json({ sent: 0, reason: "ja-enviado" });

  const viewers = Object.keys(sharing.autorizados ?? {});
  const tokens: string[] = [];
  const refs: { viewer: string; key: string }[] = [];
  await Promise.all(
    viewers.map(async (viewer) => {
      const snap = await db.ref(`push_tokens/${viewer}`).get();
      const v = (snap.val() ?? {}) as Record<string, { token?: unknown }>;
      for (const [key, item] of Object.entries(v)) {
        if (typeof item?.token === "string") {
          tokens.push(item.token);
          refs.push({ viewer, key });
        }
      }
    }),
  );
  if (tokens.length === 0) return NextResponse.json({ sent: 0, reason: "sem-tokens" });

  let sent = 0;
  const messaging = adminMessaging();
  for (let i = 0; i < tokens.length; i += 500) {
    const chunk = tokens.slice(i, i + 500);
    const res = await messaging.sendEachForMulticast({
      tokens: chunk,
      notification: { title: "Chegou em casa", body: `${arrival.nome} chegou em casa.` },
      data: { tipo: "chegada" },
      android: { priority: "high", notification: { channelId: "chegadas", tag: `chegada-${uid}` } },
      apns: { payload: { aps: { sound: "default" } } },
    });
    sent += res.successCount;
    // Remove tokens que não valem mais (app desinstalado etc.).
    const updates: Record<string, null> = {};
    res.responses.forEach((r, idx) => {
      const code = r.error?.code;
      if (!r.success && code && INVALID_TOKEN_CODES.has(code)) {
        const ref = refs[i + idx];
        updates[`push_tokens/${ref.viewer}/${ref.key}`] = null;
      }
    });
    if (Object.keys(updates).length) await db.ref().update(updates);
  }

  return NextResponse.json({ sent });
}
