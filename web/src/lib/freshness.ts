export type Freshness = "recente" | "atrasada" | "antiga";

/** "Há quanto tempo", em português, a partir da idade em milissegundos. */
export function relativo(ageMs: number): string {
  const s = ageMs < 0 ? 0 : Math.floor(ageMs / 1000);
  if (s < 90) return "agora";
  const m = Math.floor(s / 60);
  if (m < 60) return `há ${m} min`;
  const h = Math.floor(m / 60);
  if (h < 24) return `há ${h} h`;
  return `há ${Math.floor(h / 24)} d`;
}

export function nivel(ageMs: number): Freshness {
  if (ageMs < 3 * 60_000) return "recente";
  if (ageMs < 15 * 60_000) return "atrasada";
  return "antiga";
}

export const COR: Record<Freshness, string> = {
  recente: "#2e7d32",
  atrasada: "#ef6c00",
  antiga: "#757575",
};

