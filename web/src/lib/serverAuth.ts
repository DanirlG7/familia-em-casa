import { adminAuth } from "./firebaseAdmin";

export interface Caller {
  uid: string;
  email?: string;
}

/** Valida o ID token do Firebase enviado em "Authorization: Bearer ...". */
export async function verifyRequest(req: Request): Promise<Caller | null> {
  const m = /^Bearer (.+)$/.exec(req.headers.get("authorization") ?? "");
  if (!m) return null;
  try {
    const d = await adminAuth().verifyIdToken(m[1]);
    return { uid: d.uid, email: d.email };
  } catch {
    return null;
  }
}

export function isAdmin(uid: string): boolean {
  return (process.env.ADMIN_UIDS ?? "")
    .split(",")
    .map((s) => s.trim())
    .filter(Boolean)
    .includes(uid);
}
