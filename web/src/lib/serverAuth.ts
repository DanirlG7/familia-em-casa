import { adminAuth, adminDb } from "./firebaseAdmin";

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

export async function checkIsAdmin(uid: string): Promise<boolean> {
  if (isAdmin(uid)) return true;
  try {
    const adminSnap = await adminDb().ref(`admins/${uid}`).get();
    if (adminSnap.val() === true) return true;
    const roleSnap = await adminDb().ref(`users/${uid}/role`).get();
    if (roleSnap.val() === "admin") return true;
  } catch {
    // Falha silenciosa
  }
  return false;
}
