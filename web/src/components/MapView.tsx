"use client";
import L from "leaflet";
import "leaflet/dist/leaflet.css";
import { useEffect, useRef, useState } from "react";
import { COR, nivel, relativo } from "@/lib/freshness";
import {
  decodePolyline,
  fetchBusNetwork,
  fetchLiveBuses,
  fetchStreetAddress,
  type BusPanel,
  type LiveBus,
} from "@/lib/transit";
import type { Person } from "@/lib/usePeople";

type LayerMode = "gps" | "ruas";

interface Props {
  people: Person[];
  nowMs: number;
  focus?: { lat: number; lng: number; n: number };
  addresses?: Record<string, string>;
  activeBusLineId?: string | null;
  onClearBusLine?: () => void;
  onOpenBusLive?: (panel?: BusPanel, contextLabel?: string, lineId?: string) => void;
}

// Nomes e endereços vêm de fontes externas: SEMPRE escapar antes de inserir em HTML.
const esc = (s: string) =>
  s.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c] as string);

function createBaseTileLayer(mode: LayerMode): L.TileLayer {
  const tomtomKey = (process.env.NEXT_PUBLIC_TOMTOM_KEY ?? "").trim();
  if (mode === "gps" && tomtomKey) {
    return L.tileLayer(
      `https://api.tomtom.com/map/1/tile/basic/main/{z}/{x}/{y}.png?key=${encodeURIComponent(tomtomKey)}&tileSize=256`,
      {
        maxZoom: 20,
        attribution: "© TomTom",
      },
    );
  }
  return L.tileLayer("https://tile.openstreetmap.org/{z}/{x}/{y}.png", {
    maxZoom: 19,
    attribution: "© OpenStreetMap",
  });
}

function matchesBusLine(lineIdOrNumero: string, target: string): boolean {
  return lineIdOrNumero === target;
}

export default function MapView({
  people,
  nowMs,
  focus,
  addresses,
  activeBusLineId,
  onClearBusLine,
  onOpenBusLive,
}: Props) {
  const el = useRef<HTMLDivElement>(null);
  const map = useRef<L.Map | null>(null);
  const baseTile = useRef<L.TileLayer | null>(null);
  const peopleLayer = useRef<L.LayerGroup | null>(null);
  const routeLayer = useRef<L.LayerGroup | null>(null);
  const liveBusesLayer = useRef<L.LayerGroup | null>(null);
  const fitted = useRef(false);
  const lastFocusN = useRef<number | undefined>(undefined);

  const onOpenBusLiveRef = useRef(onOpenBusLive);
  onOpenBusLiveRef.current = onOpenBusLive;
  const addressesRef = useRef(addresses);
  addressesRef.current = addresses;

  const [layerMode, setLayerMode] = useState<LayerMode>("gps");
  const [activeLineLabel, setActiveLineLabel] = useState<string>("");
  const [activeLiveCount, setActiveLiveCount] = useState<number>(0);

  useEffect(() => {
    if (!el.current || map.current) return;
    const m = L.map(el.current).setView([-15.601, -56.097], 15);
    baseTile.current = createBaseTileLayer("gps").addTo(m);
    routeLayer.current = L.layerGroup().addTo(m);
    liveBusesLayer.current = L.layerGroup().addTo(m);
    peopleLayer.current = L.layerGroup().addTo(m);

    const handlePopupOpen = (event: L.PopupEvent) => {
      const root = event.popup.getElement();
      if (!root) return;

      const btns = root.querySelectorAll<HTMLButtonElement>("[data-bus-panel]");
      btns.forEach((btn) => {
        btn.onclick = () => {
          const panel = (btn.dataset.busPanel as BusPanel) || "live";
          const ctx = btn.dataset.busCtx;
          const lineId = btn.dataset.busLine;
          onOpenBusLiveRef.current?.(panel, ctx || undefined, lineId || undefined);
        };
      });

      const addrEl = root.querySelector<HTMLElement>("[data-lazy-addr]");
      if (addrEl && addrEl.dataset.loaded !== "1") {
        const uid = addrEl.dataset.uid ?? "";
        const existing = addressesRef.current?.[uid];
        if (existing) {
          addrEl.textContent = `📍 ${existing}`;
          addrEl.dataset.loaded = "1";
          return;
        }
        const lat = Number(addrEl.dataset.lat);
        const lng = Number(addrEl.dataset.lng);
        if (Number.isFinite(lat) && Number.isFinite(lng)) {
          fetchStreetAddress(lat, lng).then((resolved) => {
            if (!addrEl.isConnected) return;
            addrEl.dataset.loaded = "1";
            addrEl.textContent = resolved ? `📍 ${resolved}` : "📍 Endereço aproximado indisponível";
          });
        }
      }
    };

    m.on("popupopen", handlePopupOpen);
    map.current = m;
    return () => {
      m.off("popupopen", handlePopupOpen);
      m.remove();
      map.current = null;
      baseTile.current = null;
      peopleLayer.current = null;
      routeLayer.current = null;
      liveBusesLayer.current = null;
      fitted.current = false;
    };
  }, []);

  useEffect(() => {
    const m = map.current;
    if (!m) return;
    if (baseTile.current) {
      m.removeLayer(baseTile.current);
    }
    baseTile.current = createBaseTileLayer(layerMode).addTo(m);
    baseTile.current.bringToBack();
  }, [layerMode]);

  // Exibe sob demanda somente a rota e os ônibus ao vivo da linha escolhida no painel "Ao vivo".
  useEffect(() => {
    const m = map.current;
    const rGroup = routeLayer.current;
    const bGroup = liveBusesLayer.current;
    if (!m || !rGroup || !bGroup) return;

    rGroup.clearLayers();
    bGroup.clearLayers();

    if (!activeBusLineId) {
      setActiveLineLabel("");
      setActiveLiveCount(0);
      return;
    }

    let cancelled = false;
    const focusedThisActivation = focus?.n !== undefined && focus.n !== lastFocusN.current;

    fetchBusNetwork().then((net) => {
      if (cancelled || !net || !routeLayer.current) return;
      const line = net.lines.find(
        (l) => matchesBusLine(l.id, activeBusLineId) || matchesBusLine(l.numero, activeBusLineId),
      );
      if (line) {
        setActiveLineLabel(`${line.numero} · ${line.nome}`);
      } else {
        setActiveLineLabel(activeBusLineId);
      }

      const trajetos = net.trajetos.filter(
        (t) => matchesBusLine(t.idLinha, activeBusLineId) || matchesBusLine(t.numeroLinha, activeBusLineId),
      );
      const allBounds: L.LatLngTuple[] = [];
      const seenStops = new Set<string>();

      trajetos.forEach((trajeto, idx) => {
        const coords = decodePolyline(trajeto.poly);
        if (coords.length >= 2) {
          allBounds.push(...coords);
          L.polyline(coords, {
            color: idx === 0 ? "#187d63" : "#3949ab",
            weight: 4.5,
            opacity: 0.85,
            dashArray: idx === 0 ? undefined : "7 7",
          })
            .bindPopup(
              `<div class="map-popup">
                <strong>🚌 Linha ${esc(trajeto.numeroLinha)}</strong>
                <small>${esc(trajeto.sentido.toUpperCase())}${trajeto.headsign ? ` · Sentido ${esc(trajeto.headsign)}` : ""}</small>
                ${trajeto.km ? `<small>${trajeto.km.toFixed(1)} km · ~${trajeto.min ?? "--"} min</small>` : ""}
              </div>`,
            )
            .addTo(routeLayer.current!);
        }

        for (const stopIdx of trajeto.stopIndices) {
          const stop = net.stops[stopIdx];
          if (!stop || !Number.isFinite(stop.lat) || !Number.isFinite(stop.lng) || seenStops.has(stop.id)) continue;
          seenStops.add(stop.id);
          L.circleMarker([stop.lat, stop.lng], {
            radius: 4,
            color: "#ffffff",
            weight: 1.5,
            fillColor: idx === 0 ? "#187d63" : "#3949ab",
            fillOpacity: 0.95,
          })
            .bindPopup(
              `<div class="map-popup">
                <strong>🚏 ${esc(stop.nome)}</strong>
                ${stop.endereco ? `<small>${esc(stop.endereco)}</small>` : ""}
              </div>`,
            )
            .addTo(routeLayer.current!);
        }
      });

      if (!focusedThisActivation && allBounds.length >= 2 && map.current) {
        map.current.fitBounds(allBounds, { padding: [50, 50], maxZoom: 15 });
      }
    });

    const renderLiveBuses = (buses: LiveBus[]) => {
      if (cancelled || !liveBusesLayer.current) return;
      liveBusesLayer.current.clearLayers();
      const matching = buses.filter(
        (b) => matchesBusLine(b.idLinha, activeBusLineId) || matchesBusLine(b.numeroLinha, activeBusLineId),
      );
      setActiveLiveCount(matching.length);
      if (matching.length > 0) {
        setActiveLineLabel((prev) => prev || `${matching[0].numeroLinha} · ${matching[0].nomeLinha}`);
      }

      for (const bus of matching) {
        const icon = L.divIcon({
          className: "",
          iconSize: [74, 28],
          iconAnchor: [37, 14],
          html: `<div class="live-bus-pin">🚌 <span>${esc(bus.numeroLinha)}</span></div>`,
        });
        const destino = bus.nomeTrajeto ? `Sentido: ${bus.nomeTrajeto}` : bus.nomeLinha;
        const meta = [`Veículo ${bus.prefixo}`, bus.placa, `${bus.speedKmh} km/h`].filter(Boolean).join(" · ");
        const timing = [
          bus.partidaProgramada ? `Saída ${bus.partidaProgramada}` : null,
          bus.previsaoChegada ? `Previsão ${bus.previsaoChegada}` : null,
          bus.percentTrajeto !== null ? `${bus.percentTrajeto}%` : null,
        ]
          .filter(Boolean)
          .join(" · ");

        const popupHtml = `<div class="map-popup">
          <strong>🚌 Linha ${esc(bus.numeroLinha)} — ${esc(bus.nomeLinha)}</strong>
          <small>${esc(destino)}</small>
          <small>${esc(meta)}</small>
          ${bus.pontoMaisProximo ? `<small>📍 Próximo: ${esc(bus.pontoMaisProximo)}</small>` : ""}
          ${timing ? `<small>⏱️ ${esc(timing)}</small>` : ""}
          ${onOpenBusLiveRef.current ? `<button type="button" class="map-popup-btn" data-bus-panel="pontos" data-bus-line="${esc(bus.idLinha)}" data-bus-ctx="Linha ${esc(bus.numeroLinha)}">🕒 Ver horários da linha</button>` : ""}
        </div>`;

        L.marker([bus.lat, bus.lng], { icon, zIndexOffset: 500 })
          .bindPopup(popupHtml)
          .addTo(liveBusesLayer.current);
      }
    };

    const refresh = () => {
      fetchLiveBuses().then((buses) => {
        if (!cancelled) renderLiveBuses(buses);
      });
    };

    refresh();
    const poll = setInterval(refresh, 10_000);
    return () => {
      cancelled = true;
      clearInterval(poll);
    };
  }, [activeBusLineId, focus?.n]);

  useEffect(() => {
    const m = map.current;
    const g = peopleLayer.current;
    if (!m || !g) return;
    g.clearLayers();
    const pts: L.LatLngTuple[] = [];
    for (const p of people) {
      if (p.lat === undefined || p.lng === undefined || p.ts === undefined) continue;
      const age = nowMs - p.ts;
      const cor = COR[nivel(age)];
      const inTransit = typeof p.speedKmh === "number" && p.speedKmh >= 12;
      const streetAddr = addresses?.[p.uid];
      const addrHtml = streetAddr
        ? `<small>📍 ${esc(streetAddr)}</small>`
        : `<small data-lazy-addr data-uid="${esc(p.uid)}" data-lat="${p.lat}" data-lng="${p.lng}">📍 Buscando rua…</small>`;
      const transitHtml = inTransit
        ? `<span class="transit-badge">🚌 Em deslocamento (~${Math.round(p.speedKmh!)} km/h)</span>`
        : "";
      const accHtml = typeof p.acc === "number" ? `<small>Precisão ± ${Math.round(p.acc)} m</small>` : "";
      const busCtx = streetAddr ? `${p.nome} · ${streetAddr}` : p.nome;
      const busBtnHtml = onOpenBusLive
        ? `<button type="button" class="map-popup-btn" data-bus-panel="live" data-bus-ctx="${esc(busCtx)}">🚌 Ônibus ao vivo</button>`
        : "";

      const icon = L.divIcon({
        className: "",
        iconSize: [40, 40],
        iconAnchor: [20, 20],
        html: `<div class="pin" style="background:${cor}">${esc(p.nome.charAt(0).toUpperCase())}</div>
               <div class="pin-label">${inTransit ? "🚌 " : ""}${esc(p.nome)} · ${relativo(age)}</div>`,
      });
      const popupHtml = `<div class="map-popup">
        <strong>${esc(p.nome)}</strong>
        ${addrHtml}
        <small>Atualizado ${relativo(age)}</small>
        ${accHtml}
        ${transitHtml}
        ${busBtnHtml}
      </div>`;

      L.marker([p.lat, p.lng], { icon }).bindPopup(popupHtml).addTo(g);
      pts.push([p.lat, p.lng]);
    }
    if (!fitted.current && pts.length) {
      fitted.current = true;
      if (pts.length === 1) m.setView(pts[0], 15);
      else m.fitBounds(pts, { padding: [60, 60], maxZoom: 16 });
    }
  }, [people, nowMs, addresses, onOpenBusLive]);

  useEffect(() => {
    if (focus && map.current) {
      lastFocusN.current = focus.n;
      map.current.setView([focus.lat, focus.lng], 16);
    }
  }, [focus]);

  return (
    <div className="map-wrapper">
      <div ref={el} className="map" />
      <div className="map-layer-bar" role="region" aria-label="Estilo do mapa e ônibus ao vivo">
        <div className="layer-segmented" role="group" aria-label="Mapa base">
          <button
            type="button"
            className={`layer-pill ${layerMode === "gps" ? "active" : ""}`}
            onClick={() => setLayerMode("gps")}
          >
            📍 GPS
          </button>
          <button
            type="button"
            className={`layer-pill ${layerMode === "ruas" ? "active" : ""}`}
            onClick={() => setLayerMode("ruas")}
          >
            🗺️ Ruas
          </button>
        </div>
        {onOpenBusLive && (
          <button
            type="button"
            className={`bus-live-btn ${activeBusLineId ? "highlight" : ""}`}
            onClick={() => onOpenBusLive("live", undefined, activeBusLineId ?? undefined)}
          >
            🚌 Ao vivo
          </button>
        )}
      </div>
      {activeBusLineId && (
        <div className="map-active-route-bar" role="status">
          <span>
            🚌 <strong>{activeLineLabel || `Linha ${activeBusLineId}`}</strong>
            {` · ${activeLiveCount} ao vivo`}
          </span>
          {onClearBusLine && (
            <button type="button" onClick={onClearBusLine}>
              ✕ Limpar rota
            </button>
          )}
        </div>
      )}
    </div>
  );
}
