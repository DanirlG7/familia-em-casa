"use client";
import { useCallback, useEffect, useMemo, useState } from "react";
import {
  fetchBusNetwork,
  fetchLiveBuses,
  formatMinutesToHHMM,
  type BusNetwork,
  type BusPanel,
  type BusTrajeto,
  type LiveBus,
} from "@/lib/transit";

interface Props {
  open: boolean;
  initialPanel: BusPanel;
  initialLineId?: string | null;
  contextLabel?: string;
  onSelectOnMap?: (selection: { lineId: string; lat?: number; lng?: number }) => void;
  onClose: () => void;
}

type DayKey = "u" | "s" | "d";

const TABS: { id: BusPanel; label: string }[] = [
  { id: "live", label: "Frota ao vivo" },
  { id: "linhas", label: "Linhas" },
  { id: "pontos", label: "Horários e pontos" },
];

const DAY_LABELS: { id: DayKey; label: string }[] = [
  { id: "u", label: "Dias úteis" },
  { id: "s", label: "Sábados" },
  { id: "d", label: "Domingos" },
];

function defaultDayKey(): DayKey {
  const dow = new Date().getDay();
  if (dow === 0) return "d";
  if (dow === 6) return "s";
  return "u";
}

function nowMinutesOfDay(): number {
  const d = new Date();
  return d.getHours() * 60 + d.getMinutes();
}

/** Painel nativo para consultar ônibus em tempo real, rotas e horários de Cuiabá/VG sem sair do app. */
export default function BusLiveDrawer({
  open,
  initialPanel,
  initialLineId,
  contextLabel,
  onSelectOnMap,
  onClose,
}: Props) {
  const [panel, setPanel] = useState<BusPanel>(initialPanel);
  const [buses, setBuses] = useState<LiveBus[]>([]);
  const [network, setNetwork] = useState<BusNetwork | null>(null);
  const [loadingLive, setLoadingLive] = useState(false);
  const [loadingNetwork, setLoadingNetwork] = useState(false);
  const [lastUpdatedLabel, setLastUpdatedLabel] = useState<string | null>(null);
  const [query, setQuery] = useState("");
  const [selectedLineId, setSelectedLineId] = useState<string>("");
  const [selectedTrajetoId, setSelectedTrajetoId] = useState<string>("");
  const [dayKey, setDayKey] = useState<DayKey>(() => defaultDayKey());

  const loadLive = useCallback(async () => {
    setLoadingLive(true);
    try {
      const list = await fetchLiveBuses();
      setBuses(list);
      const now = new Date();
      setLastUpdatedLabel(now.toLocaleTimeString("pt-BR", { hour: "2-digit", minute: "2-digit", second: "2-digit" }));
    } finally {
      setLoadingLive(false);
    }
  }, []);

  useEffect(() => {
    if (!open) return;
    setPanel(initialPanel);
    setDayKey(defaultDayKey());
    if (initialLineId) {
      setSelectedLineId(initialLineId);
      setSelectedTrajetoId("");
    }
  }, [open, initialPanel, initialLineId]);

  useEffect(() => {
    if (!open) return;
    let active = true;

    loadLive();
    const poll = setInterval(() => {
      if (active) loadLive();
    }, 10_000);

    if (!network) {
      setLoadingNetwork(true);
      fetchBusNetwork().then((net) => {
        if (!active) return;
        setLoadingNetwork(false);
        if (net) {
          setNetwork(net);
          setSelectedLineId((prev) => prev || net.lines[0]?.id || "");
        }
      });
    }

    return () => {
      active = false;
      clearInterval(poll);
    };
  }, [open, loadLive, network]);

  useEffect(() => {
    if (!open) return;
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === "Escape") onClose();
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [open, onClose]);

  const liveCountByLine = useMemo(() => {
    const map = new Map<string, number>();
    for (const b of buses) {
      map.set(b.idLinha, (map.get(b.idLinha) ?? 0) + 1);
    }
    return map;
  }, [buses]);

  const firstBusByLine = useMemo(() => {
    const map = new Map<string, LiveBus>();
    for (const b of buses) {
      if (!map.has(b.idLinha)) map.set(b.idLinha, b);
    }
    return map;
  }, [buses]);

  const sortedLines = useMemo(() => {
    if (!network) return [];
    return [...network.lines].sort((a, b) =>
      a.numero.localeCompare(b.numero, "pt-BR", { numeric: true, sensitivity: "base" }),
    );
  }, [network]);

  const normalizedQuery = query.trim().toLocaleLowerCase("pt-BR");

  const filteredBuses = useMemo(() => {
    if (!normalizedQuery) return buses;
    return buses.filter((b) => {
      const hay = `${b.numeroLinha} ${b.nomeLinha} ${b.nomeTrajeto ?? ""} ${b.pontoMaisProximo ?? ""} ${b.prefixo} ${b.empresa ?? ""}`
        .toLocaleLowerCase("pt-BR");
      return hay.includes(normalizedQuery);
    });
  }, [buses, normalizedQuery]);

  const filteredLines = useMemo(() => {
    if (!normalizedQuery) return sortedLines;
    return sortedLines.filter((l) =>
      `${l.numero} ${l.nome}`.toLocaleLowerCase("pt-BR").includes(normalizedQuery),
    );
  }, [sortedLines, normalizedQuery]);

  const lineTrajetos = useMemo<BusTrajeto[]>(() => {
    if (!network || !selectedLineId) return [];
    return network.trajetos.filter(
      (t) => t.idLinha === selectedLineId || t.numeroLinha === selectedLineId,
    );
  }, [network, selectedLineId]);

  const activeTrajeto = useMemo<BusTrajeto | null>(() => {
    if (lineTrajetos.length === 0) return null;
    return lineTrajetos.find((t) => t.id === selectedTrajetoId) ?? lineTrajetos[0];
  }, [lineTrajetos, selectedTrajetoId]);

  const currentSchedule = useMemo(() => {
    if (!activeTrajeto) return [];
    return activeTrajeto.horarios[dayKey] ?? [];
  }, [activeTrajeto, dayKey]);

  const openScheduleForLine = (lineId: string, trajetoId?: string) => {
    setSelectedLineId(lineId);
    setSelectedTrajetoId(trajetoId ?? "");
    setPanel("pontos");
  };

  if (!open) return null;

  const nowMins = nowMinutesOfDay();
  const todayKey = defaultDayKey();

  return (
    <div
      className="bus-drawer-backdrop"
      role="dialog"
      aria-modal="true"
      aria-label="Ônibus ao vivo em Cuiabá e Várzea Grande"
      onClick={(event) => {
        if (event.target === event.currentTarget) onClose();
      }}
    >
      <aside className="bus-drawer">
        <header className="bus-drawer-header">
          <div className="bus-drawer-title">
            <strong>Ônibus ao vivo · Cuiabá &amp; VG</strong>
            {contextLabel ? (
              <small>{contextLabel}</small>
            ) : (
              <small>
                {buses.length > 0
                  ? `${buses.length} ônibus circulando agora${lastUpdatedLabel ? ` · ${lastUpdatedLabel}` : ""}`
                  : "Frota em tempo real, rotas e horários"}
              </small>
            )}
          </div>
          <div className="bus-drawer-header-actions">
            <button
              type="button"
              className="bus-refresh-btn"
              onClick={loadLive}
              disabled={loadingLive}
              title="Atualizar posições agora"
              aria-label="Atualizar posições agora"
            >
              {loadingLive ? "…" : "↻"}
            </button>
            <button
              type="button"
              className="bus-drawer-close"
              onClick={onClose}
              aria-label="Fechar painel de ônibus"
            >
              ✕
            </button>
          </div>
        </header>

        <div className="bus-drawer-tabs" role="tablist" aria-label="Visualização de ônibus">
          {TABS.map((tab) => (
            <button
              key={tab.id}
              type="button"
              role="tab"
              aria-selected={panel === tab.id}
              className={panel === tab.id ? "active" : ""}
              onClick={() => setPanel(tab.id)}
            >
              {tab.label}
              {tab.id === "live" && buses.length > 0 ? ` (${buses.length})` : ""}
            </button>
          ))}
        </div>

        <div className="bus-drawer-native">
          {panel !== "pontos" && (
            <div className="bus-search-bar">
              <input
                type="search"
                value={query}
                onChange={(e) => setQuery(e.target.value)}
                placeholder={
                  panel === "live"
                    ? "Buscar linha (ex: 308), destino, ponto ou prefixo..."
                    : "Buscar número ou nome da linha..."
                }
                aria-label="Buscar linha ou ônibus"
              />
              {query && (
                <button type="button" className="bus-search-clear" onClick={() => setQuery("")} aria-label="Limpar busca">
                  ✕
                </button>
              )}
            </div>
          )}

          {panel === "live" && (
            <div className="bus-scroll-list">
              <div className="bus-status-banner">
                <span>
                  <i className="bus-status-dot" />
                  {loadingLive && buses.length === 0
                    ? "Conectando à frota ao vivo..."
                    : `${filteredBuses.length} de ${buses.length} ônibus ao vivo (atualiza a cada 10s)`}
                </span>
              </div>

              {!loadingLive && buses.length === 0 && (
                <div className="bus-empty-state">
                  <strong>Nenhum veículo retornado no momento</strong>
                  <p>Toque em atualizar (↻) ou verifique sua conexão com a internet.</p>
                </div>
              )}

              {buses.length > 0 && filteredBuses.length === 0 && (
                <div className="bus-empty-state">
                  <strong>Nenhum ônibus encontrado para &ldquo;{query}&rdquo;</strong>
                  <p>Tente buscar apenas o número da linha ou nome do terminal.</p>
                </div>
              )}

              {filteredBuses.map((bus) => (
                <article key={bus.id} className="bus-card">
                  <div className="bus-card-top">
                    <span className="bus-line-pill">{bus.numeroLinha}</span>
                    <div className="bus-card-heading">
                      <strong>{bus.nomeLinha}</strong>
                      {bus.nomeTrajeto && <small>Sentido: {bus.nomeTrajeto}</small>}
                    </div>
                    <span className={`bus-speed-tag ${bus.speedKmh >= 5 ? "moving" : "stopped"}`}>
                      {bus.speedKmh} km/h
                    </span>
                  </div>

                  <div className="bus-card-meta">
                    {bus.pontoMaisProximo && <span>📍 Próximo: {bus.pontoMaisProximo}</span>}
                    <span>
                      🚌 Veículo {bus.prefixo}
                      {bus.placa ? ` · ${bus.placa}` : ""}
                      {bus.empresa ? ` · ${bus.empresa}` : ""}
                    </span>
                    {(bus.partidaProgramada || bus.previsaoChegada || bus.percentTrajeto !== null) && (
                      <span>
                        ⏱️
                        {bus.partidaProgramada ? ` Saída ${bus.partidaProgramada}` : ""}
                        {bus.previsaoChegada ? ` · Previsão ${bus.previsaoChegada}` : ""}
                        {bus.percentTrajeto !== null ? ` · ${bus.percentTrajeto}% do trajeto` : ""}
                      </span>
                    )}
                  </div>

                  <div className="bus-card-actions">
                    {onSelectOnMap && (
                      <button
                        type="button"
                        className="bus-btn-primary"
                        onClick={() => {
                          onSelectOnMap({ lineId: bus.idLinha, lat: bus.lat, lng: bus.lng });
                          onClose();
                        }}
                      >
                        📍 Ver no mapa
                      </button>
                    )}
                    <button
                      type="button"
                      className="bus-btn-secondary"
                      onClick={() => openScheduleForLine(bus.idLinha, bus.idTrajeto)}
                    >
                      🕒 Horários
                    </button>
                  </div>
                </article>
              ))}
            </div>
          )}

          {panel === "linhas" && (
            <div className="bus-scroll-list">
              {loadingNetwork && !network && (
                <div className="bus-empty-state">
                  <strong>Carregando catálogo de linhas e rotas…</strong>
                </div>
              )}

              {network && (
                <>
                  <div className="bus-status-banner">
                    <span>{filteredLines.length} linhas cadastradas em Cuiabá e Várzea Grande</span>
                  </div>
                  {filteredLines.map((line) => {
                    const activeCount = liveCountByLine.get(line.id) ?? 0;
                    const trajCount = network.trajetos.filter((t) => t.idLinha === line.id).length;
                    const firstBus = firstBusByLine.get(line.id);
                    return (
                      <article key={line.id} className="bus-card">
                        <div className="bus-card-top">
                          <span className="bus-line-pill">{line.numero}</span>
                          <div className="bus-card-heading">
                            <strong>{line.nome}</strong>
                            <small>{trajCount} trajeto(s) cadastrado(s)</small>
                          </div>
                          {activeCount > 0 ? (
                            <span className="bus-live-count">{activeCount} ao vivo</span>
                          ) : (
                            <span className="bus-offline-count">0 agora</span>
                          )}
                        </div>
                        <div className="bus-card-actions">
                          {onSelectOnMap && (
                            <button
                              type="button"
                              className="bus-btn-primary"
                              onClick={() => {
                                onSelectOnMap({
                                  lineId: line.id,
                                  lat: firstBus?.lat,
                                  lng: firstBus?.lng,
                                });
                                onClose();
                              }}
                            >
                              📍 Ver rota no mapa
                            </button>
                          )}
                          <button
                            type="button"
                            className="bus-btn-secondary"
                            onClick={() => openScheduleForLine(line.id)}
                          >
                            🕒 Ver horários
                          </button>
                        </div>
                      </article>
                    );
                  })}
                </>
              )}
            </div>
          )}

          {panel === "pontos" && (
            <div className="bus-scroll-list">
              {loadingNetwork && !network && (
                <div className="bus-empty-state">
                  <strong>Carregando horários e paradas…</strong>
                </div>
              )}

              {network && (
                <>
                  <div className="bus-schedule-controls">
                    <label className="bus-select-label">
                      <span>Linha</span>
                      <select
                        value={selectedLineId}
                        onChange={(e) => {
                          setSelectedLineId(e.target.value);
                          setSelectedTrajetoId("");
                        }}
                      >
                        {sortedLines.map((line) => {
                          const cnt = liveCountByLine.get(line.id) ?? 0;
                          return (
                            <option key={line.id} value={line.id}>
                              {line.numero} — {line.nome}
                              {cnt > 0 ? ` (${cnt} ao vivo)` : ""}
                            </option>
                          );
                        })}
                      </select>
                    </label>

                    {lineTrajetos.length > 0 && (
                      <div className="bus-trajeto-chips">
                        {lineTrajetos.map((t) => (
                          <button
                            key={t.id}
                            type="button"
                            className={activeTrajeto?.id === t.id ? "active" : ""}
                            onClick={() => setSelectedTrajetoId(t.id)}
                          >
                            {t.sentido.toUpperCase()}
                            {t.headsign ? ` · ${t.headsign}` : ""}
                          </button>
                        ))}
                      </div>
                    )}

                    <div className="bus-day-tabs" role="group" aria-label="Tipo de dia">
                      {DAY_LABELS.map((d) => (
                        <button
                          key={d.id}
                          type="button"
                          className={dayKey === d.id ? "active" : ""}
                          onClick={() => setDayKey(d.id)}
                        >
                          {d.label}
                        </button>
                      ))}
                    </div>
                  </div>

                  {activeTrajeto && (
                    <>
                      <div className="bus-route-summary">
                        <span>
                          {activeTrajeto.empresa ?? "Transporte Urbano"}
                          {activeTrajeto.km ? ` · ${activeTrajeto.km.toFixed(1)} km` : ""}
                          {activeTrajeto.min ? ` · ~${activeTrajeto.min} min` : ""}
                        </span>
                        {onSelectOnMap && (
                          <button
                            type="button"
                            className="bus-btn-primary"
                            onClick={() => {
                              const firstBus = firstBusByLine.get(activeTrajeto.idLinha);
                              onSelectOnMap({
                                lineId: activeTrajeto.idLinha,
                                lat: firstBus?.lat,
                                lng: firstBus?.lng,
                              });
                              onClose();
                            }}
                          >
                            📍 Ver rota no mapa
                          </button>
                        )}
                      </div>

                      <div className="bus-section-block">
                        <h4>Horários de saída ({currentSchedule.length})</h4>
                        {currentSchedule.length === 0 ? (
                          <p className="bus-muted">Sem horários programados para este dia.</p>
                        ) : (
                          <div className="bus-schedule-grid">
                            {currentSchedule.map((mins, idx) => {
                              const isUpcoming = dayKey === todayKey && mins >= nowMins && mins <= nowMins + 90;
                              return (
                                <span
                                  key={`${mins}_${idx}`}
                                  className={`bus-time-chip ${isUpcoming ? "upcoming" : ""}`}
                                >
                                  {formatMinutesToHHMM(mins)}
                                </span>
                              );
                            })}
                          </div>
                        )}
                      </div>

                      <div className="bus-section-block">
                        <h4>Pontos do trajeto ({activeTrajeto.stopIndices.length})</h4>
                        <ol className="bus-stops-seq">
                          {activeTrajeto.stopIndices.map((stopIdx, seqIdx) => {
                            const stop = network.stops[stopIdx];
                            if (!stop) return null;
                            return (
                              <li key={`${stop.id}_${seqIdx}`}>
                                <strong>{stop.nome}</strong>
                                {stop.endereco && <small>{stop.endereco}</small>}
                              </li>
                            );
                          })}
                        </ol>
                      </div>
                    </>
                  )}
                </>
              )}
            </div>
          )}
        </div>

        <footer className="bus-drawer-footer">
          <span>Dados em tempo real Ponto.OS · Cuiabá &amp; Várzea Grande</span>
        </footer>
      </aside>
    </div>
  );
}
