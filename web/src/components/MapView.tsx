"use client";
import L from "leaflet";
import "leaflet/dist/leaflet.css";
import { useEffect, useRef, useState } from "react";
import { COR, nivel, relativo } from "@/lib/freshness";
import { fetchNearbyBusStops, fetchStreetAddress, type BusPanel } from "@/lib/transit";
import type { Person } from "@/lib/usePeople";

type LayerMode = "ruas" | "onibus";

interface Props {
  people: Person[];
  nowMs: number;
  focus?: { lat: number; lng: number; n: number };
  addresses?: Record<string, string>;
  onOpenBusLive?: (panel?: BusPanel, contextLabel?: string) => void;
}

// Nomes e endereços vêm de fontes externas: SEMPRE escapar antes de inserir em HTML.
const esc = (s: string) =>
  s.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c] as string);

function createBaseTileLayer(mode: LayerMode): L.TileLayer {
  if (mode === "onibus") {
    return L.tileLayer("https://tile.memomaps.de/tilegen/{z}/{x}/{y}.png", {
      maxZoom: 18,
      attribution: "© OpenStreetMap · © ÖPNVKarte",
    });
  }
  return L.tileLayer("https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}{r}.png", {
    subdomains: "abcd",
    maxZoom: 19,
    attribution: "© OpenStreetMap · © CARTO",
  });
}

export default function MapView({ people, nowMs, focus, addresses, onOpenBusLive }: Props) {
  const el = useRef<HTMLDivElement>(null);
  const map = useRef<L.Map | null>(null);
  const baseTile = useRef<L.TileLayer | null>(null);
  const peopleLayer = useRef<L.LayerGroup | null>(null);
  const busStopsLayer = useRef<L.LayerGroup | null>(null);
  const fitted = useRef(false);

  const onOpenBusLiveRef = useRef(onOpenBusLive);
  onOpenBusLiveRef.current = onOpenBusLive;
  const addressesRef = useRef(addresses);
  addressesRef.current = addresses;

  const [layerMode, setLayerMode] = useState<LayerMode>("ruas");
  const [zoomHint, setZoomHint] = useState(false);

  useEffect(() => {
    if (!el.current || map.current) return;
    const m = L.map(el.current).setView([-15.601, -56.097], 15);
    baseTile.current = createBaseTileLayer("ruas").addTo(m);
    busStopsLayer.current = L.layerGroup().addTo(m);
    peopleLayer.current = L.layerGroup().addTo(m);

    const handlePopupOpen = (event: L.PopupEvent) => {
      const root = event.popup.getElement();
      if (!root) return;

      const btn = root.querySelector<HTMLButtonElement>("[data-bus-panel]");
      if (btn) {
        btn.onclick = () => {
          const panel = (btn.dataset.busPanel as BusPanel) || "live";
          const ctx = btn.dataset.busCtx;
          onOpenBusLiveRef.current?.(panel, ctx || undefined);
        };
      }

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
            if (resolved) {
              addrEl.textContent = `📍 ${resolved}`;
            } else {
              addrEl.textContent = "📍 Endereço aproximado indisponível";
            }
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
      busStopsLayer.current = null;
      fitted.current = false;
    };
  }, []);

  useEffect(() => {
    const m = map.current;
    const stopsGroup = busStopsLayer.current;
    if (!m || !stopsGroup) return;

    if (baseTile.current) {
      m.removeLayer(baseTile.current);
    }
    baseTile.current = createBaseTileLayer(layerMode).addTo(m);
    baseTile.current.bringToBack();

    if (layerMode === "ruas") {
      stopsGroup.clearLayers();
      setZoomHint(false);
      return;
    }

    let cancelled = false;
    let debounceTimer: ReturnType<typeof setTimeout> | undefined;

    const loadStops = () => {
      if (cancelled || !map.current || !busStopsLayer.current) return;
      const zoom = map.current.getZoom();
      if (zoom < 14) {
        busStopsLayer.current.clearLayers();
        setZoomHint(true);
        return;
      }
      setZoomHint(false);
      const center = map.current.getCenter();
      fetchNearbyBusStops(center.lat, center.lng).then((stops) => {
        if (cancelled || !busStopsLayer.current) return;
        busStopsLayer.current.clearLayers();
        for (const stop of stops) {
          const stopTitle = stop.name ?? "Ponto de ônibus";
          const amenities: string[] = [];
          if (stop.shelter) amenities.push("Com abrigo");
          if (stop.bench) amenities.push("Com banco");
          const icon = L.divIcon({
            className: "",
            iconSize: [24, 24],
            iconAnchor: [12, 12],
            html: `<div class="bus-stop-pin" title="${esc(stopTitle)}">🚏</div>`,
          });
          const popupHtml = `<div class="map-popup">
            <strong>🚏 ${esc(stopTitle)}</strong>
            ${amenities.length > 0 ? `<small>${esc(amenities.join(" · "))}</small>` : "<small>Parada de transporte público</small>"}
            ${onOpenBusLiveRef.current ? `<button type="button" class="map-popup-btn" data-bus-panel="pontos" data-bus-ctx="${esc(stopTitle)}">🚌 Ver linhas e horários</button>` : ""}
          </div>`;
          L.marker([stop.lat, stop.lng], { icon }).bindPopup(popupHtml).addTo(busStopsLayer.current);
        }
      });
    };

    const onMoveEnd = () => {
      if (debounceTimer) clearTimeout(debounceTimer);
      debounceTimer = setTimeout(loadStops, 450);
    };

    loadStops();
    m.on("moveend", onMoveEnd);
    return () => {
      cancelled = true;
      if (debounceTimer) clearTimeout(debounceTimer);
      m.off("moveend", onMoveEnd);
    };
  }, [layerMode]);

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
        ? `<button type="button" class="map-popup-btn" data-bus-panel="live" data-bus-ctx="${esc(busCtx)}">🚌 Ver ônibus ao vivo</button>`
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
    if (focus && map.current) map.current.setView([focus.lat, focus.lng], 16);
  }, [focus]);

  return (
    <div className="map-wrapper">
      <div ref={el} className="map" />
      <div className="map-layer-bar" role="region" aria-label="Camadas do mapa">
        <div className="layer-segmented" role="group" aria-label="Estilo do mapa">
          <button
            type="button"
            className={`layer-pill ${layerMode === "ruas" ? "active" : ""}`}
            onClick={() => setLayerMode("ruas")}
          >
            🗺️ Ruas
          </button>
          <button
            type="button"
            className={`layer-pill ${layerMode === "onibus" ? "active" : ""}`}
            onClick={() => setLayerMode("onibus")}
          >
            🚌 Ônibus
          </button>
        </div>
        {onOpenBusLive && (
          <button
            type="button"
            className={`bus-live-btn ${layerMode === "onibus" ? "highlight" : ""}`}
            onClick={() => onOpenBusLive(layerMode === "onibus" ? "linhas" : "live")}
          >
            🚌 Ao vivo
          </button>
        )}
      </div>
      {zoomHint && (
        <div className="map-zoom-hint" role="status">
          Aproxime o zoom para ver pontos 🚏
        </div>
      )}
    </div>
  );
}
