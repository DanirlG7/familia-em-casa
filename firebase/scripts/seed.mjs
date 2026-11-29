// Popula o EMULADOR com 3 pessoas fictícias (Cuiabá). Nunca usa dados reais.
// Uso: npm run emulators (em um terminal) e npm run seed (em outro).
process.env.FIREBASE_AUTH_EMULATOR_HOST ??= "127.0.0.1:9099";
process.env.FIREBASE_DATABASE_EMULATOR_HOST ??= "127.0.0.1:9000";

import { initializeApp } from "firebase-admin/app";
import { getAuth } from "firebase-admin/auth";
import { getDatabase } from "firebase-admin/database";

const projectId = "demo-familia-localizacao";
initializeApp({ projectId, databaseURL: `http://127.0.0.1:9000?ns=${projectId}-default-rtdb` });
const auth = getAuth();
const db = getDatabase();

const pessoas = [
  { uid: "ana",   nome: "Ana (teste)",   email: "ana@teste.local",   lat: -15.6014, lng: -56.0979 },
  { uid: "bruno", nome: "Bruno (teste)", email: "bruno@teste.local", lat: -15.5961, lng: -56.0967 },
  { uid: "carla", nome: "Carla (teste)", email: "carla@teste.local", lat: -15.6100, lng: -56.1000 },
];
const casa = { lat: -15.6050, lng: -56.0900, raio: 150 };

for (const p of pessoas) {
  try { await auth.deleteUser(p.uid); } catch {}
  await auth.createUser({ uid: p.uid, email: p.email, password: "teste123", displayName: p.nome });
  await db.ref(`users/${p.uid}`).set({ nome: p.nome, avisoChegada: true });
  await db.ref(`home_private/${p.uid}`).set(casa); // casa é privada: só o dono lê
}

// Ana compartilha (ativo) com Bruno; Carla está pausada; Bruno não compartilha com ninguém.
await db.ref("sharing/ana").set({ status: "ativo", autorizados: { bruno: true }, nomes: { bruno: "Bruno (teste)" } });
await db.ref("shared_with_me/bruno/ana").set(true);
await db.ref("locations/ana").set({ lat: pessoas[0].lat, lng: pessoas[0].lng, ts: Date.now(), acc: 12 });

await db.ref("sharing/carla").set({ status: "pausado", autorizados: { ana: true, bruno: true }, nomes: { ana: "Ana (teste)", bruno: "Bruno (teste)" } });
await db.ref("shared_with_me/ana/carla").set(true);
await db.ref("shared_with_me/bruno/carla").set(true);

console.log("Seed concluído. Login de teste: ana@teste.local / teste123 (idem bruno, carla).");
process.exit(0);
