"use client";
import { User } from "firebase/auth";
import { useEffect, useMemo, useState } from "react";
import Shell from "@/components/Shell";

interface Row { uid: string; email: string | null; nome: string | null; criadoEm: string; ultimoAcesso: string | null; desativado: boolean; status: string; autorizados: number; }
type Filter = "todos" | "ativo" | "pausado" | "encerrado";
const fmt = (value: string | null) => value ? new Date(value).toLocaleString("pt-BR", { dateStyle: "medium", timeStyle: "short" }) : "—";
const statusName = (value: string) => value === "ativo" ? "Compartilhando" : value === "pausado" ? "Pausado" : "Encerrado";

export default function AdminPage() { return <Shell>{(user) => <Admin user={user} />}</Shell>; }

function Admin({ user }: { user: User }) {
  const [rows, setRows] = useState<Row[] | null>(null);
  const [erro, setErro] = useState<string | null>(null);
  const [query, setQuery] = useState("");
  const [filter, setFilter] = useState<Filter>("todos");
  useEffect(() => {
    let live = true;
    (async () => {
      try {
        const token = await user.getIdToken();
        const response = await fetch("/api/admin/users", { headers: { Authorization: `Bearer ${token}` } });
        if (response.status === 403) throw new Error("Sua conta não tem permissão de administrador.");
        if (!response.ok) throw new Error("Não foi possível carregar as contas agora.");
        const result = (await response.json()) as { users: Row[] };
        if (live) setRows(result.users);
      } catch (error) { if (live) setErro((error as Error).message); }
    })();
    return () => { live = false; };
  }, [user]);

  const data = rows ?? [];
  const filtered = useMemo(() => data.filter((row) => {
    const matchesFilter = filter === "todos" || row.status === filter;
    const text = `${row.nome ?? ""} ${row.email ?? ""}`.toLocaleLowerCase("pt-BR");
    return matchesFilter && text.includes(query.trim().toLocaleLowerCase("pt-BR"));
  }), [data, filter, query]);
  const ativos = data.filter((row) => row.status === "ativo").length;
  const pausados = data.filter((row) => row.status === "pausado").length;
  const encerrados = data.filter((row) => row.status !== "ativo" && row.status !== "pausado").length;

  return <div className="admin-layout">
    <section className="admin-notice"><span className="admin-notice-icon"><svg width="20" height="20" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d="M12 22s8-4 8-11V5l-8-3-8 3v6c0 7 8 11 8 11Z"/><path d="m9 12 2 2 4-4"/></svg></span><p>O painel mostra dados das contas e do estado do compartilhamento. <strong>Não exibe localizações nem endereços de casa.</strong> O acesso administrativo fica restrito à conta autorizada.</p></section>
    {erro && <div className="admin-error" role="alert"><strong>Não foi possível abrir a administração</strong><span>{erro}</span></div>}
    {!erro && !rows && <div className="loading-inline"><span className="loading-mark">F</span> Carregando contas…</div>}
    {rows && <>
      <div className="admin-stats">
        <article className="stat-card"><span className="stat-icon stat-total">◎</span><span className="stat-label">Contas cadastradas</span><strong>{data.length}</strong><small>no Família em Casa</small></article>
        <article className="stat-card"><span className="stat-icon stat-active">●</span><span className="stat-label">Compartilhando</span><strong>{ativos}</strong><small>com compartilhamento ativo</small></article>
        <article className="stat-card"><span className="stat-icon stat-paused">Ⅱ</span><span className="stat-label">Pausadas</span><strong>{pausados}</strong><small>podem retomar pelo app</small></article>
        <article className="stat-card"><span className="stat-icon stat-ended">○</span><span className="stat-label">Sem compartilhamento</span><strong>{encerrados}</strong><small>encerradas ou inativas</small></article>
      </div>
      <section className="card admin-users-card">
        <div className="admin-table-heading"><div><span className="section-kicker">VISÃO GERAL</span><h2>Contas do aplicativo</h2><p>Consulte o acesso e o estado de cada conta.</p></div><span className="people-count">{filtered.length}</span></div>
        <div className="admin-toolbar"><label className="admin-search"><svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" aria-hidden="true"><circle cx="11" cy="11" r="7"/><path d="m20 20-4-4"/></svg><input aria-label="Buscar por nome ou e-mail" placeholder="Buscar nome ou e-mail" value={query} onChange={(event) => setQuery(event.target.value)} /></label><div className="filter-tabs" aria-label="Filtrar por compartilhamento">{(["todos", "ativo", "pausado", "encerrado"] as Filter[]).map((value) => <button key={value} className={filter === value ? "selected" : ""} onClick={() => setFilter(value)}>{value === "todos" ? "Todas" : statusName(value)}</button>)}</div></div>
        <div className="admin-table-wrap">{filtered.length === 0 ? <div className="admin-empty"><strong>Nenhuma conta encontrada</strong><span>Ajuste a busca ou escolha outro filtro.</span></div> : <table className="admin-table"><thead><tr><th>Familiar</th><th>Compartilhamento</th><th>Acessos aprovados</th><th>Último acesso</th><th>Conta</th></tr></thead><tbody>{filtered.map((row) => <tr key={row.uid}><td><div className="admin-person"><span className="admin-avatar">{(row.nome ?? row.email ?? "F").charAt(0).toUpperCase()}</span><span><strong>{row.nome ?? "Sem nome"}</strong><small>{row.email ?? "Sem e-mail"}</small></span></div></td><td><span className={`account-status ${row.status === "ativo" ? "status-active" : row.status === "pausado" ? "status-paused" : "status-ended"}`}><i />{statusName(row.status)}</span></td><td>{row.autorizados}</td><td>{fmt(row.ultimoAcesso)}</td><td><span className={`account-status ${row.desativado ? "status-disabled" : "status-enabled"}`}><i />{row.desativado ? "Desativada" : "Ativa"}</span></td></tr>)}</tbody></table>}</div>
        <p className="admin-footnote">Os dados exibidos não incluem coordenadas nem histórico de localização.</p>
      </section>
    </>}
  </div>;
}
