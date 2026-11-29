import { NextResponse } from "next/server";
import { adminAuth, adminDb } from "@/lib/firebaseAdmin";
import { checkIsAdmin, isAdmin, verifyRequest } from "@/lib/serverAuth";

export const dynamic = "force-dynamic";
export const runtime = "nodejs";

export async function GET(req: Request) {
  const caller = await verifyRequest(req);
  if (!caller) return NextResponse.json({ error: "unauthorized" }, { status: 401 });
  const ok = isAdmin(caller.uid) || await checkIsAdmin(caller.uid);
  if (!ok) return NextResponse.json({ error: "forbidden" }, { status: 403 });

  const [list, usersS, sharingS, locationsS, connS, viewsS] = await Promise.all([
    adminAuth().listUsers(1000),
    adminDb().ref("users").get(),
    adminDb().ref("sharing").get(),
    adminDb().ref("locations").get(),
    adminDb().ref("audit_connections").limitToLast(200).get(),
    adminDb().ref("audit_views").limitToLast(300).get(),
  ]);

  const users = (usersS.val() ?? {}) as Record<string, { nome?: string }>;
  const sharing = (sharingS.val() ?? {}) as Record<
    string,
    { status?: string; autorizados?: Record<string, unknown>; nomes?: Record<string, string> }
  >;
  const rawLocations = (locationsS.val() ?? {}) as Record<
    string,
    { lat?: number; lng?: number; ts?: number; acc?: number }
  >;
  const rawConns = (connS.val() ?? {}) as Record<string, any>;
  const rawViews = (viewsS.val() ?? {}) as Record<string, any>;

  // Histórico de conexões formatado (mais recente primeiro)
  const connections = Object.entries(rawConns)
    .map(([id, item]) => ({
      id,
      tipo: item.tipo ?? "cancelamento",
      autor: item.autor ?? "",
      autorNome: item.autorNome ?? (users[item.autor]?.nome || "Familiar"),
      canceladoPor: item.canceladoPor ?? null,
      donoUid: item.donoUid ?? "",
      donoNome: item.donoNome ?? (users[item.donoUid]?.nome || "Familiar"),
      membroUid: item.membroUid ?? "",
      membroNome: item.membroNome ?? (users[item.membroUid]?.nome || "Familiar"),
      motivo: item.motivo ?? (item.tipo === "cancelamento" ? "vínculo_desfeito" : "autorizado"),
      ts: typeof item.ts === "number" ? item.ts : Date.now(),
    }))
    .sort((a, b) => b.ts - a.ts);

  // Histórico de quem olhou quem formatado (mais recente primeiro)
  const views = Object.entries(rawViews)
    .map(([id, item]) => ({
      id,
      viewerUid: item.viewerUid ?? "",
      viewerNome: item.viewerNome ?? (users[item.viewerUid]?.nome || "Familiar"),
      targetUid: item.targetUid ?? "",
      targetNome: item.targetNome ?? (users[item.targetUid]?.nome || "Familiar"),
      plataforma: item.plataforma ?? "Web/App",
      ts: typeof item.ts === "number" ? item.ts : Date.now(),
    }))
    .sort((a, b) => b.ts - a.ts);

  // Mapeia cancelamentos por UID
  const cancelamentosPorUid = new Map<string, { desc: string; ts: number }>();
  for (const c of connections) {
    if (c.tipo === "cancelamento") {
      if (c.donoUid && !cancelamentosPorUid.has(c.donoUid)) {
        cancelamentosPorUid.set(c.donoUid, {
          desc: `Cancelou com ${c.membroNome}`,
          ts: c.ts,
        });
      }
      if (c.membroUid && !cancelamentosPorUid.has(c.membroUid)) {
        cancelamentosPorUid.set(c.membroUid, {
          desc: `Vínculo com ${c.donoNome} desfeito`,
          ts: c.ts,
        });
      }
    }
  }

  const rows = list.users.map((u) => {
    const nome = users[u.uid]?.nome ?? u.displayName ?? null;
    const userSharing = sharing[u.uid] ?? {};
    const autKeys = Object.keys(userSharing.autorizados ?? {});
    const nomesMap = userSharing.nomes ?? {};
    const autorizadosNomes = autKeys.map((k) => nomesMap[k] ?? users[k]?.nome ?? "Familiar");
    const cancelInfo = cancelamentosPorUid.get(u.uid);

    return {
      uid: u.uid,
      email: u.email ?? null,
      nome,
      criadoEm: u.metadata.creationTime,
      ultimoAcesso: u.metadata.lastSignInTime || null,
      desativado: u.disabled,
      status: userSharing.status ?? "encerrado",
      autorizados: autKeys.length,
      autorizadosNomes,
      canceladoRecente: !!cancelInfo,
      ultimoCancelamento: cancelInfo?.desc ?? null,
      ultimoCancelamentoTs: cancelInfo?.ts ?? null,
    };
  });

  // Localizações formatadas para o mapa do Admin
  const locations: Record<string, { lat: number; lng: number; ts: number; acc?: number; nome: string }> = {};
  for (const [uid, loc] of Object.entries(rawLocations)) {
    if (typeof loc.lat === "number" && typeof loc.lng === "number" && typeof loc.ts === "number") {
      locations[uid] = {
        lat: loc.lat,
        lng: loc.lng,
        ts: loc.ts,
        acc: loc.acc,
        nome: users[uid]?.nome || "Familiar",
      };
    }
  }

  const stats = {
    total: rows.length,
    ativos: rows.filter((r) => r.status === "ativo").length,
    pausados: rows.filter((r) => r.status === "pausado").length,
    encerrados: rows.filter((r) => r.status !== "ativo" && r.status !== "pausado").length,
    cancelamentos: connections.filter((c) => c.tipo === "cancelamento").length,
    visualizacoes: views.length,
  };

  return NextResponse.json({
    users: rows,
    connections,
    views,
    locations,
    stats,
  });
}
