import { App, cert, getApps, initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { getDatabase } from "firebase-admin/database";
import { getMessaging } from "firebase-admin/messaging";

/**
 * Só roda no servidor (rotas /api). O Admin SDK IGNORA as regras do banco:
 * por isso cada rota valida quem chamou e só lê o estritamente necessário.
 */
function app(): App {
  const existing = getApps()[0];
  if (existing) return existing;

  // Desenvolvimento local contra o emulador (sem conta de serviço).
  const emuDb = process.env.FIREBASE_DATABASE_EMULATOR_HOST;
  if (emuDb) {
    const projectId = process.env.NEXT_PUBLIC_FIREBASE_PROJECT_ID ?? "demo-familia-localizacao";
    return initializeApp({ projectId, databaseURL: `http://${emuDb}?ns=${projectId}-default-rtdb` });
  }

  const b64 = process.env.FIREBASE_SERVICE_ACCOUNT_BASE64;
  const databaseURL = process.env.FIREBASE_DATABASE_URL;
  if (!b64 || !databaseURL) throw new Error("Variáveis do Firebase Admin ausentes.");
  const sa = JSON.parse(Buffer.from(b64, "base64").toString("utf8"));
  return initializeApp({ credential: cert(sa), databaseURL });
}

export const adminAuth = () => getAuth(app());
export const adminDb = () => getDatabase(app());
export const adminMessaging = () => getMessaging(app());
