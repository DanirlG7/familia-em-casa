import { NextResponse } from "next/server";
import { adminAuth, adminDb } from "@/lib/firebaseAdmin";
import { isAdmin, verifyRequest } from "@/lib/serverAuth";

export const dynamic = "force-dynamic";
export const runtime = "nodejs";

/**
 * Lista contas para o administrador. DE PROPÓSITO não lê posições, casa nem
 * quem vê quem: só metadados da conta e o estado do compartilhamento.
 */
export async function GET(req: Request) {
  const caller = await verifyRequest(req);
  if (!caller) return NextResponse.json({ error: "unauthorized" }, { status: 401 });
  if (!isAdmin(caller.uid)) return NextResponse.json({ error: "forbidden" }, { status: 403 });

  const [list, usersS, sharingS] = await Promise.all([
    adminAuth().listUsers(1000),
    adminDb().ref("users").get(),
    adminDb().ref("sharing").get(),
  ]);
  const users = (usersS.val() ?? {}) as Record<string, { nome?: string }>;
  const sharing = (sharingS.val() ?? {}) as Record<string, { status?: string; autorizados?: Record<string, unknown> }>;

  const rows = list.users.map((u) => ({
    uid: u.uid,
    email: u.email ?? null,
    nome: users[u.uid]?.nome ?? u.displayName ?? null,
    criadoEm: u.metadata.creationTime,
    ultimoAcesso: u.metadata.lastSignInTime || null,
    desativado: u.disabled,
    status: sharing[u.uid]?.status ?? "encerrado",
    autorizados: Object.keys(sharing[u.uid]?.autorizados ?? {}).length,
  }));
  return NextResponse.json({ users: rows });
}
