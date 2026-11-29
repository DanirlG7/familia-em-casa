"use client";
import dynamic from "next/dynamic";
import { User } from "firebase/auth";
import { useEffect, useMemo, useState } from "react";
import BusLiveDrawer from "@/components/BusLiveDrawer";
import Shell from "@/components/Shell";
import type { BusPanel } from "@/lib/transit";
import type { Person } from "@/lib/usePeople";

const MapView = dynamic(() => import("@/components/MapView"), { ssr: false });

interface UserRow {
  uid: string;
  email: string | null;
  nome: string | null;
  criadoEm: string;
  ultimoAcesso: string | null;
  desativado: boolean;
  status: string;
  autorizados: number;
  autorizadosNomes?: string[];
  canceladoRecente?: boolean;
  ultimoCancelamento?: string | null;
  ultimoCancelamentoTs?: number | null;
}

interface ConnectionEvent {
  id: string;
  tipo: string;
  autor: string;
  autorNome: string;
  canceladoPor: string | null;
  donoUid: string;
  donoNome: string;
  membroUid: string;
  membroNome: string;
  motivo: string;
  ts: number;
}

interface ViewLog {
  id: string;
  viewerUid: string;
  viewerNome: string;
  targetUid: string;
  targetNome: string;
  plataforma: string;
  ts: number;
}

interface LocationItem {
  lat: number;
  lng: number;
  ts: number;
  acc?: number;
  nome: string;
}

type MainTab = "contas" | "vinculos" | "visualizacoes" | "mapa";
type Filter = "todos" | "ativo" | "pausado" | "encerrado" | "cancelados";

const fmt = (value: string | number | null) => {
  if (!value) return "—";
  const d = typeof value === "number" ? new Date(value) : new Date(value);
  return d.toLocaleString("pt-BR", { dateStyle: "short", timeStyle: "medium" });
};

const statusName = (value: string) =>
  value === "ativo" ? "Compartilhando" : value === "pausado" ? "Pausado" : "Encerrado";

export default function AdminPage() {
  return <Shell>{(user) => <Admin user={user} />}</Shell>;
}

function Admin({ user }: { user: User }) {
  const [tab, setTab] = useState<MainTab>("contas");
  const [users, setUsers] = useState<UserRow[] | null>(null);
  const [connections, setConnections] = useState<ConnectionEvent[]>([]);
  const [views, setViews] = useState<ViewLog[]>([]);
  const [locations, setLocations] = useState<Record<string, LocationItem>>({});
  const [erro, setErro] = useState<string | null>(null);

  const [query, setQuery] = useState("");
  const [filter, setFilter] = useState<Filter>("todos");
  const [activeBusLineId, setActiveBusLineId] = useState<string | null>(null);
  const [busFocus, setBusFocus] = useState<{ lat: number; lng: number; n: number } | undefined>();
  const [busDrawer, setBusDrawer] = useState<{ open: boolean; panel: BusPanel; contextLabel?: string; lineId?: string }>({
    open: false,
    panel: "live",
  });

  useEffect(() => {
    let live = true;
    (async () => {
      try {
        const token = await user.getIdToken();
        const response = await fetch("/api/admin/users", {
          headers: { Authorization: `Bearer ${token}` },
        });
        if (response.status === 403) throw new Error("Sua conta não tem permissão de administrador.");
        if (!response.ok) throw new Error("Não foi possível carregar os dados administrativos.");
        const result = await response.json();
        if (live) {
          setUsers(result.users || []);
          setConnections(result.connections || []);
          setViews(result.views || []);
          setLocations(result.locations || {});
        }
      } catch (error) {
        if (live) setErro((error as Error).message);
      }
    })();
    return () => {
      live = false;
    };
  }, [user]);

  const data = users ?? [];
  const filteredUsers = useMemo(() => {
    return data.filter((row) => {
      const matchesFilter =
        filter === "todos"
          ? true
          : filter === "cancelados"
          ? row.canceladoRecente
          : row.status === filter;
      const text = `${row.nome ?? ""} ${row.email ?? ""} ${row.ultimoCancelamento ?? ""}`.toLocaleLowerCase("pt-BR");
      return matchesFilter && text.includes(query.trim().toLocaleLowerCase("pt-BR"));
    });
  }, [data, filter, query]);

  const filteredConnections = useMemo(() => {
    const q = query.trim().toLocaleLowerCase("pt-BR");
    if (!q) return connections;
    return connections.filter(
      (c) =>
        c.donoNome.toLowerCase().includes(q) ||
        c.membroNome.toLowerCase().includes(q) ||
        c.motivo.toLowerCase().includes(q)
    );
  }, [connections, query]);

  const filteredViews = useMemo(() => {
    const q = query.trim().toLocaleLowerCase("pt-BR");
    if (!q) return views;
    return views.filter(
      (v) =>
        v.viewerNome.toLowerCase().includes(q) ||
        v.targetNome.toLowerCase().includes(q)
    );
  }, [views, query]);

  const ativos = data.filter((row) => row.status === "ativo").length;
  const canceladosCount = connections.filter((c) => c.tipo === "cancelamento").length;

  const mapPeople: Person[] = useMemo(() => {
    return Object.entries(locations).map(([uid, loc]) => ({
      uid,
      nome: loc.nome,
      lat: loc.lat,
      lng: loc.lng,
      ts: loc.ts,
      acc: loc.acc,
    }));
  }, [locations]);

  return (
    <div className="admin-layout">
      <section className="admin-notice">
        <span className="admin-notice-icon">
          <svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
            <path d="M12 22s8-4 8-11V5l-8-3-8 3v6c0 7 8 11 8 11Z" />
            <path d="m9 12 2 2 4-4" />
          </svg>
        </span>
        <p>
          <strong>Painel Geral da Família (Administrador).</strong> Controle centralizado de contas, auditoria de vínculos rompidos, registro de quem visualizou a localização e mapa geral ao vivo.
        </p>
      </section>

      {erro && (
        <div className="admin-error" role="alert">
          <strong>Não foi possível abrir a administração</strong>
          <span>{erro}</span>
        </div>
      )}

      {!erro && !users && (
        <div className="loading-inline">
          <span className="loading-mark">F</span> Carregando central do administrador…
        </div>
      )}

      {users && (
        <>
          <div className="admin-stats">
            <article className="stat-card">
              <span className="stat-icon stat-total">👥</span>
              <span className="stat-label">Contas cadastradas</span>
              <strong>{data.length}</strong>
              <small>membros no aplicativo</small>
            </article>
            <article className="stat-card">
              <span className="stat-icon stat-active">🟢</span>
              <span className="stat-label">Compartilhando</span>
              <strong>{ativos}</strong>
              <small>localização ativa agora</small>
            </article>
            <article className="stat-card">
              <span className="stat-icon stat-paused" style={{ color: "#d32f2f" }}>⚠️</span>
              <span className="stat-label">Vínculos Cancelados</span>
              <strong style={{ color: "#d32f2f" }}>{canceladosCount}</strong>
              <small>cancelamentos registrados</small>
            </article>
            <article className="stat-card">
              <span className="stat-icon stat-ended">👁️</span>
              <span className="stat-label">Visualizações Auditadas</span>
              <strong>{views.length}</strong>
              <small>consultas de localização</small>
            </article>
          </div>

          {/* Abas Principais do Administrador */}
          <div className="admin-nav-tabs" style={{ display: "flex", gap: "8px", borderBottom: "1px solid var(--border)", paddingBottom: "8px" }}>
            <button
              className={`filter-btn ${tab === "contas" ? "selected" : ""}`}
              onClick={() => { setTab("contas"); setQuery(""); }}
              style={{ padding: "8px 16px", borderRadius: "8px", cursor: "pointer", fontWeight: tab === "contas" ? "bold" : "normal" }}
            >
              👥 Contas do Aplicativo ({data.length})
            </button>
            <button
              className={`filter-btn ${tab === "vinculos" ? "selected" : ""}`}
              onClick={() => { setTab("vinculos"); setQuery(""); }}
              style={{ padding: "8px 16px", borderRadius: "8px", cursor: "pointer", fontWeight: tab === "vinculos" ? "bold" : "normal" }}
            >
              🔗 Auditoria de Vínculos ({connections.length})
            </button>
            <button
              className={`filter-btn ${tab === "visualizacoes" ? "selected" : ""}`}
              onClick={() => { setTab("visualizacoes"); setQuery(""); }}
              style={{ padding: "8px 16px", borderRadius: "8px", cursor: "pointer", fontWeight: tab === "visualizacoes" ? "bold" : "normal" }}
            >
              👁️ Log de Visualizações ({views.length})
            </button>
            <button
              className={`filter-btn ${tab === "mapa" ? "selected" : ""}`}
              onClick={() => { setTab("mapa"); setQuery(""); }}
              style={{ padding: "8px 16px", borderRadius: "8px", cursor: "pointer", fontWeight: tab === "mapa" ? "bold" : "normal" }}
            >
              🗺️ Central no Mapa ({mapPeople.length})
            </button>
          </div>

          {/* TAB 1: CONTAS DO APLICATIVO */}
          {tab === "contas" && (
            <section className="card admin-users-card">
              <div className="admin-table-heading">
                <div>
                  <span className="section-kicker">GESTÃO DE CONTAS</span>
                  <h2>Contas e Status dos Membros</h2>
                  <p>Consulte quem está ativo, autorizações e se algum membro teve o vínculo cancelado.</p>
                </div>
                <span className="people-count">{filteredUsers.length}</span>
              </div>
              <div className="admin-toolbar">
                <label className="admin-search">
                  <svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" aria-hidden="true">
                    <circle cx="11" cy="11" r="7" />
                    <path d="m20 20-4-4" />
                  </svg>
                  <input
                    aria-label="Buscar membro por nome ou e-mail"
                    placeholder="Buscar por nome ou e-mail"
                    value={query}
                    onChange={(e) => setQuery(e.target.value)}
                  />
                </label>
                <div className="filter-tabs" aria-label="Filtrar por estado">
                  {(["todos", "ativo", "pausado", "encerrado", "cancelados"] as Filter[]).map((val) => (
                    <button
                      key={val}
                      className={filter === val ? "selected" : ""}
                      onClick={() => setFilter(val)}
                    >
                      {val === "todos"
                        ? "Todas"
                        : val === "cancelados"
                        ? "⚠️ Com Cancelamento"
                        : statusName(val)}
                    </button>
                  ))}
                </div>
              </div>

              <div className="admin-table-wrap">
                {filteredUsers.length === 0 ? (
                  <div className="admin-empty">
                    <strong>Nenhuma conta encontrada</strong>
                    <span>Ajuste a busca ou escolha outro filtro.</span>
                  </div>
                ) : (
                  <table className="admin-table">
                    <thead>
                      <tr>
                        <th>Familiar</th>
                        <th>Compartilhamento</th>
                        <th>Vínculos Ativos</th>
                        <th>Alerta de Cancelamento</th>
                        <th>Último Acesso</th>
                        <th>Conta</th>
                      </tr>
                    </thead>
                    <tbody>
                      {filteredUsers.map((row) => (
                        <tr key={row.uid}>
                          <td>
                            <div className="admin-person">
                              <span className="admin-avatar">
                                {(row.nome ?? row.email ?? "F").charAt(0).toUpperCase()}
                              </span>
                              <span>
                                <strong>{row.nome ?? "Sem nome"}</strong>
                                <small>{row.email ?? "Sem e-mail"}</small>
                              </span>
                            </div>
                          </td>
                          <td>
                            <span className={`account-status ${row.status === "ativo" ? "status-active" : row.status === "pausado" ? "status-paused" : "status-ended"}`}>
                              <i />{statusName(row.status)}
                            </span>
                          </td>
                          <td>
                            <strong>{row.autorizados}</strong>
                            {row.autorizadosNomes && row.autorizadosNomes.length > 0 && (
                              <small style={{ display: "block", color: "var(--text-muted)" }}>
                                ({row.autorizadosNomes.join(", ")})
                              </small>
                            )}
                          </td>
                          <td>
                            {row.canceladoRecente ? (
                              <span style={{ color: "#d32f2f", fontWeight: "600", fontSize: "11px", display: "inline-flex", alignItems: "center", gap: "4px" }}>
                                🔴 {row.ultimoCancelamento}
                                {row.ultimoCancelamentoTs && (
                                  <small style={{ color: "var(--text-muted)", marginLeft: "4px" }}>
                                    ({fmt(row.ultimoCancelamentoTs)})
                                  </small>
                                )}
                              </span>
                            ) : (
                              <span style={{ color: "#2e7d32", fontSize: "11px" }}>🟢 Sem cancelamentos</span>
                            )}
                          </td>
                          <td>{fmt(row.ultimoAcesso)}</td>
                          <td>
                            <span className={`account-status ${row.desativado ? "status-disabled" : "status-enabled"}`}>
                              <i />{row.desativado ? "Desativada" : "Ativa"}
                            </span>
                          </td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                )}
              </div>
            </section>
          )}

          {/* TAB 2: AUDITORIA DE VÍNCULOS */}
          {tab === "vinculos" && (
            <section className="card admin-users-card">
              <div className="admin-table-heading">
                <div>
                  <span className="section-kicker">AUDITORIA DE RELACIONAMENTOS</span>
                  <h2>Histórico de Vínculos e Cancelamentos</h2>
                  <p>Registro permanente de quem conectou ou cancelou o compartilhamento com quem.</p>
                </div>
                <span className="people-count">{filteredConnections.length}</span>
              </div>
              <div className="admin-toolbar">
                <label className="admin-search">
                  <input
                    placeholder="Filtrar por nome de familiar..."
                    value={query}
                    onChange={(e) => setQuery(e.target.value)}
                  />
                </label>
              </div>

              <div className="admin-table-wrap">
                {filteredConnections.length === 0 ? (
                  <div className="admin-empty">
                    <strong>Nenhum histórico de cancelamento gravado ainda</strong>
                    <span>Quando alguém desvincular ou criar um acesso, ele aparecerá aqui com data e hora.</span>
                  </div>
                ) : (
                  <table className="admin-table">
                    <thead>
                      <tr>
                        <th>Data e Hora</th>
                        <th>Tipo do Evento</th>
                        <th>Dono da Localização</th>
                        <th>Familiar Vinculado</th>
                        <th>Quem Executou</th>
                        <th>Motivo</th>
                      </tr>
                    </thead>
                    <tbody>
                      {filteredConnections.map((c) => (
                        <tr key={c.id}>
                          <td><strong>{fmt(c.ts)}</strong></td>
                          <td>
                            <span style={{
                              padding: "4px 8px",
                              borderRadius: "6px",
                              fontSize: "11px",
                              fontWeight: "bold",
                              backgroundColor: c.tipo === "cancelamento" ? "#ffebee" : "#e8f5e9",
                              color: c.tipo === "cancelamento" ? "#c62828" : "#2e7d32",
                            }}>
                              {c.tipo === "cancelamento" ? "🔴 Cancelamento" : "🟢 Vínculo Criado"}
                            </span>
                          </td>
                          <td><strong>{c.donoNome}</strong></td>
                          <td><strong>{c.membroNome}</strong></td>
                          <td>{c.autorNome}</td>
                          <td><small>{c.motivo}</small></td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                )}
              </div>
            </section>
          )}

          {/* TAB 3: LOG DE VISUALIZAÇÕES */}
          {tab === "visualizacoes" && (
            <section className="card admin-users-card">
              <div className="admin-table-heading">
                <div>
                  <span className="section-kicker">AUDITORIA DE ACESSO</span>
                  <h2>Registro de Quem Olhou Quem</h2>
                  <p>Data, hora exata e dispositivo sempre que um familiar abrir a localização de outro.</p>
                </div>
                <span className="people-count">{filteredViews.length}</span>
              </div>
              <div className="admin-toolbar">
                <label className="admin-search">
                  <input
                    placeholder="Filtrar por quem olhou ou quem foi visto..."
                    value={query}
                    onChange={(e) => setQuery(e.target.value)}
                  />
                </label>
              </div>

              <div className="admin-table-wrap">
                {filteredViews.length === 0 ? (
                  <div className="admin-empty">
                    <strong>Nenhum registro de visualização gravado ainda</strong>
                    <span>Sempre que alguém abrir o mapa para ver um familiar, o log registrará a consulta.</span>
                  </div>
                ) : (
                  <table className="admin-table">
                    <thead>
                      <tr>
                        <th>Horário da Consulta</th>
                        <th>Quem Abriu o Mapa</th>
                        <th>Quem Foi Visualizado</th>
                        <th>Dispositivo / Plataforma</th>
                      </tr>
                    </thead>
                    <tbody>
                      {filteredViews.map((v) => (
                        <tr key={v.id}>
                          <td><strong>{fmt(v.ts)}</strong></td>
                          <td>
                            <span style={{ fontWeight: "600", color: "#1976d2" }}>
                              👁️ {v.viewerNome}
                            </span>
                          </td>
                          <td>
                            <span style={{ fontWeight: "600", color: "#2e7d32" }}>
                              📍 {v.targetNome}
                            </span>
                          </td>
                          <td><span className="account-status status-enabled">{v.plataforma}</span></td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                )}
              </div>
            </section>
          )}

          {/* TAB 4: CENTRAL NO MAPA */}
          {tab === "mapa" && (
            <section className="map-card" style={{ marginTop: "12px" }}>
              <div className="map-card-header">
                <div>
                  <span className="section-kicker">CENTRAL DO ADMINISTRADOR</span>
                  <h2>Visão Global da Família</h2>
                  <p>Localização em tempo real de todos os membros autorizados.</p>
                </div>
                <span className="live-pill"><span className="live-dot" /> Visão Admin</span>
              </div>
              <div className="map-frame">
                <MapView
                  people={mapPeople}
                  nowMs={Date.now()}
                  focus={busFocus}
                  activeBusLineId={activeBusLineId}
                  onClearBusLine={() => setActiveBusLineId(null)}
                  onOpenBusLive={(panel = "live", contextLabel, lineId) => setBusDrawer({ open: true, panel, contextLabel, lineId })}
                />
              </div>
              <div className="map-card-footer">
                <span>📍 Exibindo {mapPeople.length} membro(s) com posição ativa</span>
                <span className="map-footer-update"><span className="live-dot" /> Atualização contínua</span>
              </div>
            </section>
          )}
        </>
      )}
      <BusLiveDrawer
        open={busDrawer.open}
        initialPanel={busDrawer.panel}
        initialLineId={busDrawer.lineId}
        contextLabel={busDrawer.contextLabel}
        onSelectOnMap={({ lineId, lat, lng }) => {
          setActiveBusLineId(lineId);
          if (typeof lat === "number" && typeof lng === "number") {
            setBusFocus({ lat, lng, n: Date.now() });
          }
        }}
        onClose={() => setBusDrawer((prev) => ({ ...prev, open: false }))}
      />
    </div>
  );
}
