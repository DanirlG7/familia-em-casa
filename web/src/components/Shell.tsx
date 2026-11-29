"use client";
import { User, signOut } from "firebase/auth";
import Link from "next/link";
import { usePathname, useRouter } from "next/navigation";
import { ReactNode, useEffect } from "react";
import { fb } from "@/lib/firebaseClient";
import { useAuthUser } from "@/lib/useAuthUser";

const LINKS = [
  { href: "/dashboard", label: "Mapa da família", icon: "map" },
  { href: "/settings", label: "Compartilhamento", icon: "people" },
  { href: "/admin", label: "Administração", icon: "shield" },
];
const PAGE: Record<string, { title: string; subtitle: string }> = {
  "/dashboard": { title: "Mapa da família", subtitle: "Acompanhe quem compartilha a localização com você." },
  "/settings": { title: "Compartilhamento", subtitle: "Gerencie o acesso à sua localização." },
  "/admin": { title: "Administração", subtitle: "Contas e estado do serviço." },
};

function NavIcon({ kind }: { kind: string }) {
  const common = { width: 20, height: 20, viewBox: "0 0 24 24", fill: "none", stroke: "currentColor", strokeWidth: 1.8, strokeLinecap: "round" as const, strokeLinejoin: "round" as const, "aria-hidden": true as const };
  if (kind === "map") return <svg {...common}><path d="m3 6 6-3 6 3 6-3v15l-6 3-6-3-6 3V6Z"/><path d="M9 3v15M15 6v15"/></svg>;
  if (kind === "people") return <svg {...common}><path d="M16 21v-2a4 4 0 0 0-4-4H8a4 4 0 0 0-4 4v2"/><circle cx="10" cy="7" r="4"/><path d="M20 21v-2a4 4 0 0 0-3-3.87M16 3.13a4 4 0 0 1 0 7.75"/></svg>;
  return <svg {...common}><path d="M12 22s8-4 8-11V5l-8-3-8 3v6c0 7 8 11 8 11Z"/><path d="m9 12 2 2 4-4"/></svg>;
}

export default function Shell({ children }: { children: (user: User) => ReactNode }) {
  const { user, loading } = useAuthUser();
  const router = useRouter();
  const path = usePathname();
  const page = PAGE[path] ?? PAGE["/dashboard"];
  const displayName = user?.displayName?.trim() || user?.email?.split("@")[0] || "Sua conta";
  const initial = displayName.charAt(0).toUpperCase() || "F";

  useEffect(() => {
    if (!loading && !user) router.replace("/login");
  }, [loading, user, router]);

  if (loading || !user) return <div className="loading-screen"><span className="loading-mark">F</span><p>Preparando seu espaço…</p></div>;

  async function sair() {
    await signOut(fb().auth);
    router.replace("/login");
  }

  return (
    <div className="app-shell">
      <aside className="sidebar">
        <Link href="/dashboard" className="brand">
          <span className="brand-mark"><svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d="M3 10.5 12 3l9 7.5"/><path d="M5.5 9v11h13V9M9 20v-6h6v6"/><circle cx="18" cy="5" r="2" fill="currentColor" stroke="none"/></svg></span>
          <span className="brand-copy"><strong>Família</strong><small>em casa</small></span>
        </Link>
        <p className="side-label">SEU ESPAÇO</p>
        <nav className="side-navigation" aria-label="Navegação principal">
          {LINKS.map((link) => (
            <Link key={link.href} href={link.href} className={`side-link ${path === link.href ? "active" : ""}`} aria-current={path === link.href ? "page" : undefined}>
              <span className="nav-icon"><NavIcon kind={link.icon} /></span><span>{link.label}</span>{path === link.href && <span className="active-indicator" />}
            </Link>
          ))}
        </nav>
        <div className="sidebar-spacer" />
        <div className="privacy-callout"><span className="privacy-icon">✦</span><strong>Privacidade em primeiro lugar</strong><p>Só compartilhe sua localização com quem você autorizar.</p><Link href="/privacidade">Saiba como funciona <span aria-hidden="true">→</span></Link></div>
        <button className="sidebar-account" onClick={sair} aria-label="Sair da conta">
          <span className="avatar">{initial}</span><span className="account-copy"><strong>{displayName}</strong><small>Conta conectada</small></span><span className="logout-icon" aria-hidden="true">↗</span>
        </button>
      </aside>

      <div className="shell-main">
        <header className="topbar">
          <div><p className="eyebrow">FAMÍLIA EM CASA</p><h1>{page.title}</h1><p className="topbar-subtitle">{page.subtitle}</p></div>
          <div className="topbar-status"><span className="connection-dot" /> Conta protegida</div>
        </header>
        <main className="app-content">{children(user)}</main>
        <footer className="app-footer"><span>Família em Casa <span className="footer-separator">·</span> Sua localização, sob seu controle.</span><Link href="/privacidade">Privacidade</Link></footer>
      </div>

      <nav className="mobile-nav" aria-label="Navegação principal">
        {LINKS.map((link) => <Link key={link.href} href={link.href} className={`mobile-nav-link ${path === link.href ? "active" : ""}`} aria-current={path === link.href ? "page" : undefined}><NavIcon kind={link.icon} /><span>{link.label === "Mapa da família" ? "Mapa" : link.label === "Compartilhamento" ? "Compartilhar" : "Admin"}</span></Link>)}
      </nav>
    </div>
  );
}
