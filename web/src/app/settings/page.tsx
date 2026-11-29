"use client";
import { onValue, push, ref, update } from "firebase/database";
import { useEffect, useState } from "react";
import type { CSSProperties } from "react";
import Shell from "@/components/Shell";
import { fb } from "@/lib/firebaseClient";

const STATUS: Record<string, { label: string; color: string; description: string }> = {
  ativo: { label: "Ativo", color: "#21845f", description: "Sua localização está sendo compartilhada com as pessoas autorizadas." },
  pausado: { label: "Pausado", color: "#d98527", description: "O app está pausado e sua posição não está sendo compartilhada." },
  encerrado: { label: "Encerrado", color: "#78857f", description: "Nenhuma posição está sendo compartilhada no momento." },
};

export default function SettingsPage() {
  return <Shell>{(user) => <Settings uid={user.uid} />}</Shell>;
}

function Settings({ uid }: { uid: string }) {
  const [data, setData] = useState<{ status: string; autorizados: Record<string, string> } | null>(null);
  const [msg, setMsg] = useState<string | null>(null);
  useEffect(() => onValue(ref(fb().db, `sharing/${uid}`), (snapshot) => {
    const value = snapshot.val() ?? {};
    const allowed = (value.autorizados ?? {}) as Record<string, unknown>;
    const names = (value.nomes ?? {}) as Record<string, unknown>;
    setData({ status: typeof value.status === "string" ? value.status : "encerrado", autorizados: Object.fromEntries(Object.keys(allowed).map((key) => [key, typeof names[key] === "string" ? names[key] as string : "Familiar"])) });
  }), [uid]);

  async function parar(next: "pausado" | "encerrado") {
    const txt = next === "pausado" ? "Pausar o compartilhamento?" : "Encerrar o compartilhamento?";
    if (!confirm(`${txt} Sua última posição será apagada e ninguém mais a verá.`)) return;
    try {
      await update(ref(fb().db), { [`sharing/${uid}/status`]: next, [`locations/${uid}`]: null, [`arrivals/${uid}`]: null });
      setMsg(next === "pausado" ? "Compartilhamento pausado." : "Compartilhamento encerrado.");
    } catch { setMsg("Não foi possível atualizar. Verifique a conexão e tente novamente."); }
  }

  async function remover(viewer: string, nome: string) {
    if (!confirm(`Remover ${nome}? Essa pessoa deixa de ver sua localização imediatamente.`)) return;
    try {
      const evKey = push(ref(fb().db, "audit_connections")).key;
      await update(ref(fb().db), {
        [`sharing/${uid}/autorizados/${viewer}`]: null,
        [`sharing/${uid}/nomes/${viewer}`]: null,
        [`shared_with_me/${viewer}/${uid}`]: null,
        ...(evKey
          ? {
              [`audit_connections/${evKey}`]: {
                tipo: "cancelamento",
                autor: uid,
                canceladoPor: uid,
                donoUid: uid,
                membroUid: viewer,
                membroNome: nome,
                motivo: "dono_removeu_pelo_painel_web",
                ts: Date.now(),
              },
            }
          : {}),
      });
      setMsg(`${nome} não poderá mais ver sua localização.`);
    } catch { setMsg("Não foi possível remover. Verifique a conexão e tente novamente."); }
  }

  if (!data) return <div className="loading-inline"><span className="loading-mark">F</span> Carregando compartilhamento…</div>;
  const status = STATUS[data.status] ?? STATUS.encerrado;
  const list = Object.entries(data.autorizados);

  return <div className="settings-layout">
    <section className="card sharing-status-card">
      <div className="settings-card-heading"><span className="settings-icon"><svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/></svg></span><span className="status-badge" style={{ "--status-color": status.color } as CSSProperties}><i />{status.label}</span></div>
      <span className="section-kicker">CONTROLE DE PRIVACIDADE</span><h2>Meu compartilhamento</h2><p className="settings-description">{status.description} Pausar ou encerrar apaga sua última posição e vale imediatamente.</p>
      <div className="share-state-note"><span className="note-lock">⌑</span><span>Para iniciar ou retomar o GPS, use o aplicativo no celular.</span></div>
      <div className="settings-actions"><button className="secondary-action" disabled={data.status !== "ativo"} onClick={() => parar("pausado")}>Pausar compartilhamento</button><button className="danger-action" disabled={data.status === "encerrado"} onClick={() => parar("encerrado")}>Encerrar</button></div>
      {msg && <p className="settings-feedback" role="status">{msg}</p>}
    </section>

    <section className="card access-card">
      <div className="access-heading"><div><span className="section-kicker">ACESSO APROVADO POR VOCÊ</span><h2>Quem pode ver minha localização</h2></div><span className="people-count">{list.length}</span></div>
      <p className="settings-description">Somente estas pessoas podem ver sua posição quando o compartilhamento estiver ativo.</p>
      {list.length === 0 ? <div className="access-empty"><span className="empty-icon"><svg width="25" height="25" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d="M16 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2"/><circle cx="10" cy="7" r="4"/><path d="M20 8v6M23 11h-6"/></svg></span><strong>Nenhum familiar autorizado ainda</strong><span>Envie convites pelo aplicativo. Você aprova cada pessoa antes de compartilhar.</span></div> : <div className="permission-list">{list.map(([viewer, name]) => <article className="permission-item" key={viewer}><span className="permission-avatar">{name.charAt(0).toUpperCase()}</span><span className="permission-copy"><strong>{name}</strong><small>Acesso autorizado por você</small></span><button className="remove-access" onClick={() => remover(viewer, name)}>Remover acesso</button></article>)}</div>}
      <div className="privacy-reminder"><span aria-hidden="true">♡</span><span>Você pode remover alguém a qualquer momento. A pessoa perde o acesso imediatamente.</span></div>
    </section>
  </div>;
}


