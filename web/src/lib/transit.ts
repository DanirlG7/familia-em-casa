export const PONTO_OS_URLS = {
  live: "https://pontoos.com.br/",
  linhas: "https://pontoos.com.br/?painel=linhas",
  pontos: "https://pontoos.com.br/?painel=pontos",
} as const;

export const PONTO_OS_VEHICLES_URL = "https://api.pontoos.com.br/api/veiculos";
export const PONTO_OS_REDE_URL = "https://pontoos.com.br/data/rede.json";

export type BusPanel = keyof typeof PONTO_OS_URLS;

export interface BusStop {
  id: string;
  lat: number;
  lng: number;
  name: string | null;
  shelter: boolean;
  bench: boolean;
}

export interface LiveBus {
  id: string;
  prefixo: string;
  placa: string | null;
  lat: number;
  lng: number;
  speedKmh: number;
  heading: number;
  updatedAt: string | null;
  empresa: string | null;
  pontoMaisProximo: string | null;
  idLinha: string;
  numeroLinha: string;
  nomeLinha: string;
  idTrajeto: string;
  nomeTrajeto: string | null;
  sentido: string | null;
  percentTrajeto: number | null;
  partidaProgramada: string | null;
  previsaoChegada: string | null;
}

export interface BusLine {
  id: string;
  numero: string;
  nome: string;
}

export interface BusNetworkStop {
  id: string;
  nome: string;
  lat: number;
  lng: number;
  endereco: string | null;
}

export interface BusTrajeto {
  id: string;
  lineIndex: number;
  idLinha: string;
  numeroLinha: string;
  nomeLinha: string;
  sentido: string;
  headsign: string | null;
  empresa: string | null;
  km: number | null;
  min: number | null;
  stopIndices: number[];
  poly: string;
  horarios: {
    u: number[];
    s: number[];
    d: number[];
  };
}

export interface BusNetwork {
  lines: BusLine[];
  stops: BusNetworkStop[];
  trajetos: BusTrajeto[];
}

const addressCache = new Map<string, string | null>();
const addressInFlight = new Map<string, Promise<string | null>>();

const stopsCache = new Map<string, BusStop[]>();
const stopsInFlight = new Map<string, Promise<BusStop[]>>();

let networkCache: BusNetwork | null = null;
let networkInFlight: Promise<BusNetwork | null> | null = null;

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

function compareLineNumber(a: string, b: string): number {
  return a.localeCompare(b, "pt-BR", { numeric: true, sensitivity: "base" });
}

/** Converte a resposta de `/api/veiculos` do Ponto.OS em lista normalizada de ônibus ao vivo. */
export function parseLiveBuses(raw: unknown): LiveBus[] {
  if (!raw || typeof raw !== "object") return [];
  const data = (raw as { data?: unknown }).data;
  if (!Array.isArray(data)) return [];

  const buses: LiveBus[] = [];
  for (const entry of data) {
    if (!entry || typeof entry !== "object") continue;
    const item = entry as Record<string, unknown>;
    const gps = (item.gps && typeof item.gps === "object" ? item.gps : {}) as Record<string, unknown>;
    let lat = typeof gps.latitude === "number" ? gps.latitude : NaN;
    let lng = typeof gps.longitude === "number" ? gps.longitude : NaN;
    if (!Number.isFinite(lat) || !Number.isFinite(lng)) {
      const coords = gps.coordinates;
      if (Array.isArray(coords) && coords.length >= 2 && typeof coords[0] === "number" && typeof coords[1] === "number") {
        lng = coords[0];
        lat = coords[1];
      }
    }
    if (!Number.isFinite(lat) || !Number.isFinite(lng) || (lat === 0 && lng === 0)) continue;

    const sinotico = (item.sinotico && typeof item.sinotico === "object" ? item.sinotico : {}) as Record<string, unknown>;
    const numeroLinha = cleanText(sinotico.numeroLinha) ?? "Ônibus";
    const idLinha = cleanText(sinotico.idLinha) ?? numeroLinha;
    const prefixo = cleanText(item.prefixoVeiculo) ?? cleanText(item.numOrdem) ?? cleanText(item.id) ?? "—";
    const speedRaw = typeof item.velocidadeAtual === "number" && Number.isFinite(item.velocidadeAtual) ? item.velocidadeAtual : 0;
    const headingRaw = typeof item.orientacaoInt === "number" && Number.isFinite(item.orientacaoInt) ? item.orientacaoInt : 0;
    const percentRaw = typeof sinotico.percentTrajeto === "number" && Number.isFinite(sinotico.percentTrajeto)
      ? Math.max(0, Math.min(100, Math.round(sinotico.percentTrajeto)))
      : null;

    buses.push({
      id: cleanText(item.id) ?? `${idLinha}_${prefixo}`,
      prefixo,
      placa: cleanText(item.placaVeiculo),
      lat,
      lng,
      speedKmh: Math.max(0, Math.round(speedRaw)),
      heading: Math.round(headingRaw),
      updatedAt: cleanText(item.dataTransmissao),
      empresa: cleanText(item.nomeEmpresa),
      pontoMaisProximo: cleanText(sinotico.pontoMaisProximo) ?? cleanText(item.pontoMaisProximo),
      idLinha,
      numeroLinha,
      nomeLinha: cleanText(sinotico.nomeLinha) ?? `Linha ${numeroLinha}`,
      idTrajeto: cleanText(sinotico.idTrajeto) ?? "",
      nomeTrajeto: cleanText(sinotico.nomeTrajeto) ?? cleanText(sinotico.pontoInteresseFinal),
      sentido: cleanText(sinotico.sentidoTrajeto),
      percentTrajeto: percentRaw,
      partidaProgramada: cleanText(sinotico.partidaProgramada),
      previsaoChegada: cleanText(sinotico.previsaoChegada),
    });
  }

  buses.sort((a, b) => compareLineNumber(a.numeroLinha, b.numeroLinha) || compareLineNumber(a.prefixo, b.prefixo));
  return buses;
}

/** Busca os ônibus ao vivo de Cuiabá e Várzea Grande via API pública do Ponto.OS. */
export async function fetchLiveBuses(subs = "*:*:*"): Promise<LiveBus[]> {
  const url = `${PONTO_OS_VEHICLES_URL}?subs=${encodeURIComponent(subs)}`;
  const res = await fetchJsonWithTimeout(url, { cache: "no-store" }, 10_000);
  if (!res.ok) return [];
  return parseLiveBuses(res.data);
}

/** Decodifica polyline padrão Google Encoded Polyline (precisão 1e-5) em pares [lat, lng]. */
export function decodePolyline(encoded: string): [number, number][] {
  if (!encoded) return [];
  const points: [number, number][] = [];
  let index = 0;
  let lat = 0;
  let lng = 0;

  while (index < encoded.length) {
    let shift = 0;
    let result = 0;
    let byte = 0;
    do {
      if (index >= encoded.length) return points;
      byte = encoded.charCodeAt(index++) - 63;
      result |= (byte & 0x1f) << shift;
      shift += 5;
    } while (byte >= 0x20);
    lat += (result & 1) !== 0 ? ~(result >> 1) : result >> 1;

    shift = 0;
    result = 0;
    do {
      if (index >= encoded.length) return points;
      byte = encoded.charCodeAt(index++) - 63;
      result |= (byte & 0x1f) << shift;
      shift += 5;
    } while (byte >= 0x20);
    lng += (result & 1) !== 0 ? ~(result >> 1) : result >> 1;

    points.push([lat / 1e5, lng / 1e5]);
  }
  return points;
}

/** Converte minutos desde 00:00 (ex.: 290, 1450) para formato HH:MM. */
export function formatMinutesToHHMM(mins: number): string {
  if (!Number.isFinite(mins)) return "--:--";
  const norm = ((Math.floor(mins) % 1440) + 1440) % 1440;
  const hh = String(Math.floor(norm / 60)).padStart(2, "0");
  const mm = String(norm % 60).padStart(2, "0");
  return `${hh}:${mm}`;
}

function parseMinutesArray(val: unknown): number[] {
  if (!Array.isArray(val)) return [];
  return val.filter((n): n is number => typeof n === "number" && Number.isFinite(n));
}

/** Converte o dataset `/data/rede.json` do Ponto.OS com linhas, pontos, rotas e horários. */
export function parseBusNetwork(raw: unknown): BusNetwork | null {
  if (!raw || typeof raw !== "object") return null;
  const obj = raw as Record<string, unknown>;
  if (!Array.isArray(obj.lines) || !Array.isArray(obj.stops) || !Array.isArray(obj.trajetos)) {
    return null;
  }

  const lines: BusLine[] = obj.lines.map((row, idx) => {
    const arr = Array.isArray(row) ? row : [];
    const id = cleanText(arr[0]) ?? String(idx);
    const numero = cleanText(arr[1]) ?? String(idx);
    const nome = cleanText(arr[2]) ?? `Linha ${numero}`;
    return { id, numero, nome };
  });

  const stops: BusNetworkStop[] = obj.stops.map((row, idx) => {
    const arr = Array.isArray(row) ? row : [];
    return {
      id: cleanText(arr[0]) ?? String(idx),
      nome: cleanText(arr[1]) ?? "Ponto de ônibus",
      lat: typeof arr[2] === "number" && Number.isFinite(arr[2]) ? arr[2] : NaN,
      lng: typeof arr[3] === "number" && Number.isFinite(arr[3]) ? arr[3] : NaN,
      endereco: cleanText(arr[4]),
    };
  });

  const trajetos: BusTrajeto[] = [];
  for (const entry of obj.trajetos) {
    if (!entry || typeof entry !== "object") continue;
    const t = entry as Record<string, unknown>;
    const lineIndex = typeof t.l === "number" ? t.l : -1;
    const line = lines[lineIndex];
    if (!line) continue;
    const h = (t.h && typeof t.h === "object" ? t.h : {}) as Record<string, unknown>;
    trajetos.push({
      id: cleanText(t.id) ?? `${line.id}_${trajetos.length}`,
      lineIndex,
      idLinha: line.id,
      numeroLinha: line.numero,
      nomeLinha: line.nome,
      sentido: cleanText(t.s) ?? "unico",
      headsign: cleanText(t.headsign),
      empresa: cleanText(t.ag),
      km: typeof t.km === "number" && Number.isFinite(t.km) ? t.km : null,
      min: typeof t.min === "number" && Number.isFinite(t.min) ? t.min : null,
      stopIndices: Array.isArray(t.p)
        ? t.p.filter((idx): idx is number => typeof idx === "number" && idx >= 0 && idx < stops.length)
        : [],
      poly: typeof t.poly === "string" ? t.poly : "",
      horarios: {
        u: parseMinutesArray(h.u),
        s: parseMinutesArray(h.s),
        d: parseMinutesArray(h.d),
      },
    });
  }

  return { lines, stops, trajetos };
}

/** Carrega e mantém em cache na memória a rede completa de linhas, rotas e horários de Cuiabá/VG. */
export async function fetchBusNetwork(): Promise<BusNetwork | null> {
  if (networkCache) return networkCache;
  if (networkInFlight) return networkInFlight;

  networkInFlight = (async (): Promise<BusNetwork | null> => {
    const res = await fetchJsonWithTimeout(PONTO_OS_REDE_URL, undefined, 15_000);
    if (!res.ok) return null;
    const parsed = parseBusNetwork(res.data);
    if (parsed) networkCache = parsed;
    return parsed;
  })().finally(() => {
    networkInFlight = null;
  });

  return networkInFlight;
}
