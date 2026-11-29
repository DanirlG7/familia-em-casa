export const PONTO_OS_URLS = {
  live: "https://pontoos.com.br/",
  linhas: "https://pontoos.com.br/?painel=linhas",
  pontos: "https://pontoos.com.br/?painel=pontos",
} as const;

export type BusPanel = keyof typeof PONTO_OS_URLS;

export interface BusStop {
  id: string;
  lat: number;
  lng: number;
  name: string | null;
  shelter: boolean;
  bench: boolean;
}

const addressCache = new Map<string, string | null>();
const addressInFlight = new Map<string, Promise<string | null>>();

const stopsCache = new Map<string, BusStop[]>();
const stopsInFlight = new Map<string, Promise<BusStop[]>>();

/** Chave de grade aproximada (~55 m) para cache de geocodificação reversa. */
export function coordCacheKey(lat: number, lng: number): string {
  return `${Math.round(lat * 2000)},${Math.round(lng * 2000)}`;
}

function cleanText(value: unknown): string | null {
  return typeof value === "string" && value.trim().length > 0 ? value.trim() : null;
}

/** Formata endereço retornado pela API de reverse geocode da TomTom. */
export function formatTomTomAddress(data: unknown): string | null {
  if (!data || typeof data !== "object") return null;
  const addresses = (data as { addresses?: unknown }).addresses;
  if (!Array.isArray(addresses) || addresses.length === 0) return null;
  const first = addresses[0];
  if (!first || typeof first !== "object") return null;
  const addr = (first as { address?: unknown }).address;
  if (!addr || typeof addr !== "object") return null;

  const a = addr as Record<string, unknown>;
  const streetPart =
    cleanText(a.streetNameAndNumber) ??
    cleanText(a.streetName) ??
    cleanText(a.street);
  const areaPart =
    cleanText(a.municipalitySubdivision) ??
    cleanText(a.municipality);

  const combined = [streetPart, areaPart].filter((part): part is string => Boolean(part));
  if (combined.length > 0) return combined.join(" — ");

  return cleanText(a.freeformAddress);
}

/** Formata endereço retornado pelo Nominatim (OpenStreetMap). */
export function formatNominatimAddress(data: unknown): string | null {
  if (!data || typeof data !== "object") return null;
  const addr = (data as { address?: unknown }).address;
  if (!addr || typeof addr !== "object") {
    return cleanText((data as { display_name?: unknown }).display_name);
  }

  const a = addr as Record<string, unknown>;
  const road = cleanText(a.road) ?? cleanText(a.pedestrian) ?? cleanText(a.neighbourhood);
  const houseNumber = cleanText(a.house_number);
  const streetPart = road ? (houseNumber ? `${road}, ${houseNumber}` : road) : null;
  const areaPart =
    cleanText(a.suburb) ??
    cleanText(a.neighbourhood) ??
    cleanText(a.city_district) ??
    cleanText(a.city) ??
    cleanText(a.town);

  const parts = [streetPart, areaPart && areaPart !== road ? areaPart : null].filter(
    (part): part is string => Boolean(part),
  );
  if (parts.length > 0) return parts.join(" — ");

  return cleanText((data as { display_name?: unknown }).display_name);
}

async function fetchJsonWithTimeout(url: string, init?: RequestInit, timeoutMs = 8000): Promise<{ ok: boolean; data: unknown }> {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), timeoutMs);
  try {
    const res = await fetch(url, { ...init, signal: controller.signal });
    if (!res.ok) return { ok: false, data: null };
    const data = await res.json();
    return { ok: true, data };
  } catch {
    return { ok: false, data: null };
  } finally {
    clearTimeout(timer);
  }
}

/** Busca o nome da rua e bairro para coordenadas, com cache por grade e fallback Nominatim. */
export async function fetchStreetAddress(lat: number, lng: number, tomtomKey?: string): Promise<string | null> {
  if (!Number.isFinite(lat) || !Number.isFinite(lng)) return null;
  const key = coordCacheKey(lat, lng);
  if (addressCache.has(key)) return addressCache.get(key) ?? null;

  const existing = addressInFlight.get(key);
  if (existing) return existing;

  const effectiveKey = (tomtomKey ?? process.env.NEXT_PUBLIC_TOMTOM_KEY ?? "").trim();

  const task = (async (): Promise<string | null> => {
    let anySucceeded = false;

    if (effectiveKey) {
      const url = `https://api.tomtom.com/search/2/reverseGeocode/${lat},${lng}.json?key=${encodeURIComponent(effectiveKey)}&language=pt-BR`;
      const res = await fetchJsonWithTimeout(url, undefined, 8000);
      if (res.ok) {
        anySucceeded = true;
        const formatted = formatTomTomAddress(res.data);
        if (formatted) {
          addressCache.set(key, formatted);
          return formatted;
        }
      }
    }

    const nomUrl = `https://nominatim.openstreetmap.org/reverse?format=jsonv2&lat=${lat}&lon=${lng}&accept-language=pt-BR`;
    const nomRes = await fetchJsonWithTimeout(nomUrl, undefined, 8000);
    if (nomRes.ok) {
      anySucceeded = true;
      const formatted = formatNominatimAddress(nomRes.data);
      if (formatted) {
        addressCache.set(key, formatted);
        return formatted;
      }
    }

    if (anySucceeded) addressCache.set(key, null);
    return null;
  })().finally(() => {
    addressInFlight.delete(key);
  });

  addressInFlight.set(key, task);
  return task;
}

/** Distância em metros entre duas coordenadas (fórmula de Haversine). */
export function haversineMeters(lat1: number, lng1: number, lat2: number, lng2: number): number {
  const R = 6371000;
  const toRad = (deg: number) => (deg * Math.PI) / 180;
  const dLat = toRad(lat2 - lat1);
  const dLng = toRad(lng2 - lng1);
  const a =
    Math.sin(dLat / 2) ** 2 +
    Math.cos(toRad(lat1)) * Math.cos(toRad(lat2)) * Math.sin(dLng / 2) ** 2;
  return 2 * R * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

/** Calcula velocidade aproximada em km/h entre duas posições consecutivas no cliente. */
export function computeSpeedKmh(
  prev: { lat: number; lng: number; ts: number },
  curr: { lat: number; lng: number; ts: number },
): number | null {
  const dtMs = curr.ts - prev.ts;
  if (dtMs < 5_000 || dtMs > 180_000) return null;

  const dist = haversineMeters(prev.lat, prev.lng, curr.lat, curr.lng);
  if (dist < 25) return 0;

  const kmh = (dist / (dtMs / 1000)) * 3.6;
  if (!Number.isFinite(kmh) || kmh >= 160) return null;
  return Math.round(kmh);
}

/** Converte a resposta JSON da Overpass API em lista de paradas de ônibus. */
export function parseOverpassBusStops(data: unknown): BusStop[] {
  if (!data || typeof data !== "object") return [];
  const elements = (data as { elements?: unknown }).elements;
  if (!Array.isArray(elements)) return [];

  const stops: BusStop[] = [];
  for (const el of elements) {
    if (!el || typeof el !== "object") continue;
    const item = el as Record<string, unknown>;
    if (item.type !== "node") continue;
    if (typeof item.lat !== "number" || typeof item.lon !== "number") continue;
    const tags = (item.tags && typeof item.tags === "object" ? item.tags : {}) as Record<string, unknown>;
    stops.push({
      id: String(item.id ?? `${item.lat},${item.lon}`),
      lat: item.lat,
      lng: item.lon,
      name: cleanText(tags.name),
      shelter: tags.shelter === "yes",
      bench: tags.bench === "yes",
    });
  }
  return stops;
}

/** Busca paradas de ônibus próximas no OpenStreetMap (cache ~440 m). */
export async function fetchNearbyBusStops(lat: number, lng: number): Promise<BusStop[]> {
  if (!Number.isFinite(lat) || !Number.isFinite(lng)) return [];
  const gridKey = `${Math.round(lat * 250)},${Math.round(lng * 250)}`;
  if (stopsCache.has(gridKey)) return stopsCache.get(gridKey) ?? [];

  const existing = stopsInFlight.get(gridKey);
  if (existing) return existing;

  const query = `[out:json][timeout:15];node["highway"="bus_stop"](around:800,${lat.toFixed(5)},${lng.toFixed(5)});out body 30;`;

  const task = (async (): Promise<BusStop[]> => {
    const res = await fetchJsonWithTimeout(
      "https://overpass-api.de/api/interpreter",
      {
        method: "POST",
        headers: { "Content-Type": "application/x-www-form-urlencoded" },
        body: `data=${encodeURIComponent(query)}`,
      },
      12000,
    );
    if (!res.ok) return [];
    const parsed = parseOverpassBusStops(res.data);
    stopsCache.set(gridKey, parsed);
    return parsed;
  })().finally(() => {
    stopsInFlight.delete(gridKey);
  });

  stopsInFlight.set(gridKey, task);
  return task;
}
