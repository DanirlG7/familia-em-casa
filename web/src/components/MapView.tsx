"use client";
import L from "leaflet";
import "leaflet/dist/leaflet.css";
import { useEffect, useRef } from "react";
import { COR, nivel, relativo } from "@/lib/freshness";
import type { Person } from "@/lib/usePeople";

interface Props {
  people: Person[];
  nowMs: number;
  focus?: { lat: number; lng: number; n: number };
}

const TOMTOM_KEY = process.env.NEXT_PUBLIC_TOMTOM_KEY ?? "";

// Nomes vêm de usuários: SEMPRE escapar antes de pôr em HTML.
const esc = (s: string) =>
  s.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c] as string);

export default function MapView({ people, nowMs, focus }: Props) {
  const el = useRef<HTMLDivElement>(null);
  const map = useRef<L.Map | null>(null);
  const layer = useRef<L.LayerGroup | null>(null);
  const fitted = useRef(false);

  useEffect(() => {
    if (!el.current || map.current) return;
    const m = L.map(el.current).setView([-15.601, -56.097], 13);
    if (TOMTOM_KEY) {
      // Tiles de 512 px gastam menos da franquia gratuita do TomTom.
      L.tileLayer(`https://api.tomtom.com/map/1/tile/basic/main/{z}/{x}/{y}.png?key=${TOMTOM_KEY}&tileSize=512`, {
        tileSize: 512,
        zoomOffset: -1,
        maxZoom: 18,
        attribution: "© TomTom",
      }).addTo(m);
    }
    layer.current = L.layerGroup().addTo(m);
    map.current = m;
    return () => {
      m.remove();
      map.current = null;
      layer.current = null;
      fitted.current = false;
    };
  }, []);

  useEffect(() => {
    const m = map.current;
    const g = layer.current;
    if (!m || !g) return;
    g.clearLayers();
    const pts: L.LatLngTuple[] = [];
    for (const p of people) {
      if (p.lat === undefined || p.lng === undefined || p.ts === undefined) continue;
      const cor = COR[nivel(nowMs - p.ts)];
      const icon = L.divIcon({
        className: "",
        iconSize: [40, 40],
        iconAnchor: [20, 20],
        html: `<div class="pin" style="background:${cor}">${esc(p.nome.charAt(0).toUpperCase())}</div>
               <div class="pin-label">${esc(p.nome)} · ${relativo(nowMs - p.ts)}</div>`,
      });
      L.marker([p.lat, p.lng], { icon }).addTo(g);
      pts.push([p.lat, p.lng]);
    }
    if (!fitted.current && pts.length) {
      fitted.current = true;
      if (pts.length === 1) m.setView(pts[0], 15);
      else m.fitBounds(pts, { padding: [60, 60], maxZoom: 16 });
    }
  }, [people, nowMs]);

  useEffect(() => {
    if (focus && map.current) map.current.setView([focus.lat, focus.lng], 16);
  }, [focus]);

  return <div ref={el} className="map" />;
}
