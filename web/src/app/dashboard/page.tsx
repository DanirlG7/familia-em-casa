"use client";
import dynamic from "next/dynamic";
import { push, ref, set } from "firebase/database";
import { useEffect, useMemo, useRef, useState } from "react";
import BusLiveDrawer from "@/components/BusLiveDrawer";
import Shell from "@/components/Shell";
import { fb } from "@/lib/firebaseClient";
import { COR, nivel, relativo } from "@/lib/freshness";
import type { BusPanel } from "@/lib/transit";
import { useAddresses } from "@/lib/useAddresses";
import { usePeople } from "@/lib/usePeople";

const MapView = dynamic(() => import("@/components/MapView"), { ssr: false });
export default function DashboardPage() { return <Shell>{(user) => <Dashboard uid={user.uid} />}</Shell>; }

function Dashboard({ uid }: { uid: string }) {
  const { people, offsetMs } = usePeople(uid);
  const [now, setNow] = useState(() => Date.now());
  const [focus, setFocus] = useState<{ lat: number; lng: number; n: number } | undefined>();
  const [expandedUid, setExpandedUid] = useState<string | null>(null);
  const [activeBusLineId, setActiveBusLineId] = useState<string | null>(null);
  const [busDrawer, setBusDrawer] = useState<{ open: boolean; panel: BusPanel; contextLabel?: string; lineId?: string }>({
    open: false,
    panel: "live",
  });
  const loggedRef = useRef<Record<string, number>>({});

  const list = useMemo(() => Object.values(people).sort((a, b) => a.nome.localeCompare(b.nome)), [people]);
  const addresses = useAddresses(list);
  const withPosition = list.filter((p) => p.lat !== undefined && p.lng !== undefined && p.ts !== undefined);
  const sharingNow = withPosition.filter((p) => now - p.ts! < 15 * 60_000).length;

  useEffect(() => {
    for (const p of list) {
      if (p.uid === uid) continue;
      const last = loggedRef.current[p.uid] ?? 0;
      if (Date.now() - last > 120_000 && p.lat !== undefined) {
        loggedRef.current[p.uid] = Date.now();
        const evKey = push(ref(fb().db, "audit_views")).key;
        if (evKey) {
          set(ref(fb().db, `audit_views/${evKey}`), {
            viewerUid: uid,
            targetUid: p.uid,
            targetNome: p.nome,
            plataforma: "Painel Web",
            ts: Date.now(),
          }).catch(() => {});
        }
      }
    }
  }, [list, uid]);

  useEffect(() => {
    const tick = () => setNow(Date.now() + offsetMs);
    tick();
    const timer = setInterval(tick, 15_000);
    return () => clearInterval(timer);
  }, [offsetMs]);

  return <div className="dashboard-grid">
    <section className="map-card">
      <div className="map-card-header"><div><span className="section-kicker">VISÃO DA FAMÍLIA</span><h2>Localizações</h2><p>Veja no mapa quem escolheu compartilhar com você.</p></div><span className="live-pill"><span className="live-dot" /> Ao vivo</span></div>
      <div className="map-frame"><MapView people={list} nowMs={now} focus={focus} addresses={addresses} activeBusLineId={activeBusLineId} onClearBusLine={() => setActiveBusLineId(null)} onOpenBusLive={(panel = "live", contextLabel, lineId) => setBusDrawer({ open: true, panel, contextLabel, lineId })} /></div>
      <div className="map-card-footer"><span><span className="map-footer-icon">⌖</span> Cuiabá e região</span><span className="map-footer-update"><span className="live-dot" /> Atualização em tempo real</span></div>
    </section>

    <details className="people-panel mobile-sheet" open>
      <summary className="sheet-toggle"><span className="sheet-grip" /><span className="sheet-heading"><small>SEU CÍRCULO</small><strong>{list.length} {list.length === 1 ? "pessoa" : "pessoas"}</strong></span><span className="sheet-live"><i />{sharingNow} compartilhando</span><svg className="sheet-chevron" width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d="m6 9 6 6 6-6" /></svg></summary>
      <div className="people-panel-content">
        <div className="people-panel-header"><div><span className="section-kicker">SEU CÍRCULO</span><h2>Pessoas</h2></div><span className="people-count">{list.length}</span></div>
        <div className="people-summary"><span className="summary-number">{sharingNow}</span><span><strong>{sharingNow === 1 ? "pessoa compartilhando" : "pessoas compartilhando"}</strong><small>com você neste momento</small></span></div>
        {list.length === 0 ? <div className="empty-state"><span className="empty-icon"><svg width="28" height="28" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.6" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><circle cx="12" cy="8" r="4"/><path d="M5 21v-2a7 7 0 0 1 14 0v2"/></svg></span><strong>Seu círculo começa aqui</strong><p>Quando alguém autorizar você no app, essa pessoa aparecerá aqui.</p><span className="muted-hint">Os convites são feitos pelo aplicativo.</span></div> : <div className="people-list" aria-live="polite">
          {list.map((person) => {
            const hasLocation = person.lat !== undefined && person.lng !== undefined && person.ts !== undefined;
            const age = hasLocation ? Math.max(0, now - person.ts!) : 0;
            const freshness = hasLocation ? nivel(age) : null;
            const label = !hasLocation ? "Sem posição agora" : age < 60_000 ? "Atualizada agora" : freshness === "recente" ? "Posição recente" : freshness === "atrasada" ? "Pode estar atrasada" : "Posição antiga";
            const isExpanded = expandedUid === person.uid;
            const address = addresses[person.uid];
            const inTransit = typeof person.speedKmh === "number" && person.speedKmh >= 12;
            const busContext = `${person.nome} · ${address ?? "Cuiabá"}`;
            return <article className={`person-card ${isExpanded ? "expanded" : ""}`} key={person.uid}>
              <div className="person-row">
                <span className="person-avatar" style={{ background: hasLocation ? `${COR[freshness!]}18` : "var(--surface-muted)", color: hasLocation ? COR[freshness!] : "var(--text-soft)" }}>{person.nome.charAt(0).toUpperCase()}</span>
                <div className="person-info"><strong>{person.nome}</strong><span><i className="person-status-dot" style={{ background: hasLocation ? COR[freshness!] : "var(--border-strong)" }} />{label}</span>{hasLocation && address && <small className="person-address">📍 {address}</small>}{hasLocation && inTransit && <span className="transit-badge">🚌 Em deslocamento (~{person.speedKmh} km/h)</span>}{hasLocation && age >= 60_000 && <small>Atualizada {relativo(age)}</small>}</div>
                {hasLocation && <button className="locate-button" onClick={() => setFocus({ lat: person.lat!, lng: person.lng!, n: Date.now() })} aria-label={`Centralizar mapa em ${person.nome}`} title={`Centralizar ${person.nome} no mapa`}><svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><circle cx="12" cy="12" r="8"/><circle cx="12" cy="12" r="2.5"/><path d="M12 2v2M22 12h-2M12 22v-2M2 12h2"/></svg></button>}
                <button className={`person-expand ${isExpanded ? "open" : ""}`} onClick={() => setExpandedUid(isExpanded ? null : person.uid)} aria-label={`${isExpanded ? "Fechar" : "Ver detalhes de"} ${person.nome}`} aria-expanded={isExpanded}><svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d="m6 9 6 6 6-6" /></svg></button>
              </div>
              {isExpanded && <div className="person-details"><span>Precisão do GPS <strong>{typeof person.acc === "number" ? `± ${Math.round(person.acc)} m` : "indisponível"}</strong></span><span>Última atualização <strong>{hasLocation ? age < 60_000 ? "agora" : relativo(age) : "sem posição"}</strong></span>{address && <span className="person-details-full">Endereço aproximado <strong>📍 {address}</strong></span>}{hasLocation && <button type="button" className="person-bus-action" onClick={() => setBusDrawer({ open: true, panel: "live", contextLabel: busContext })}>🚌 Ver ônibus por perto</button>}</div>}
            </article>;
          })}
        </div>}
        <div className="map-legend"><span className="legend-title">ATUALIZAÇÃO DA POSIÇÃO</span><div><i style={{ background: COR.recente }} />Recente <small>até 3 min</small></div><div><i style={{ background: COR.atrasada }} />Atrasada <small>3–15 min</small></div><div><i style={{ background: COR.antiga }} />Antiga <small>mais de 15 min</small></div></div>
        <p className="privacy-note"><span aria-hidden="true">♡</span> Você só vê quem autorizou o compartilhamento com você.</p>
      </div>
    </details>
    <BusLiveDrawer
      open={busDrawer.open}
      initialPanel={busDrawer.panel}
      initialLineId={busDrawer.lineId}
      contextLabel={busDrawer.contextLabel}
      onSelectOnMap={({ lineId, lat, lng }) => {
        setActiveBusLineId(lineId);
        if (typeof lat === "number" && typeof lng === "number") {
          setFocus({ lat, lng, n: Date.now() });
        }
      }}
      onClose={() => setBusDrawer((prev) => ({ ...prev, open: false }))}
    />
  </div>;
}
