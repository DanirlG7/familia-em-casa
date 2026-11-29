import Link from "next/link";
import { notFound } from "next/navigation";

const links = [
  { label: "Mapa da família", icon: "⌖", active: true },
  { label: "Compartilhamento", icon: "♧", active: false },
  { label: "Administração", icon: "◇", active: false },
];

export default function PrototipoPage() {
  if (process.env.NODE_ENV === "production") notFound();
  return (
    <div className="app-shell prototype-shell">
      <aside className="sidebar">
        <Link href="/prototipo" className="brand"><span className="brand-mark">⌂</span><span className="brand-copy"><strong>Família</strong><small>em casa</small></span></Link>
        <p className="side-label">SEU ESPAÇO</p>
        <nav className="side-navigation" aria-label="Prévia da navegação">{links.map((item) => <div key={item.label} className={`side-link ${item.active ? "active" : ""}`}><span className="nav-icon">{item.icon}</span><span>{item.label}</span>{item.active && <span className="active-indicator" />}</div>)}</nav>
        <div className="sidebar-spacer" />
        <div className="privacy-callout"><span className="privacy-icon">✦</span><strong>Privacidade em primeiro lugar</strong><p>Só compartilhe sua localização com quem você autorizar.</p><a href="#privacidade">Saiba como funciona →</a></div>
        <div className="sidebar-account"><span className="avatar">D</span><span className="account-copy"><strong>Daniel</strong><small>Prévia da interface</small></span></div>
      </aside>
      <div className="shell-main">
        <header className="topbar"><div><p className="eyebrow">FAMÍLIA EM CASA</p><h1>Mapa da família</h1><p className="topbar-subtitle">Acompanhe quem compartilha a localização com você.</p></div><div className="topbar-status"><span className="connection-dot" /> Conta protegida</div></header>
        <main className="app-content">
          <div className="dashboard-grid">
            <section className="map-card">
              <div className="map-card-header"><div><span className="section-kicker">VISÃO DA FAMÍLIA</span><h2>Localizações</h2><p>Veja no mapa quem escolheu compartilhar com você.</p></div><span className="live-pill"><span className="live-dot" /> Ao vivo</span></div>
              <div className="map-frame">
                <div className="prototype-map" role="img" aria-label="Prévia ilustrativa do mapa de Cuiabá com três posições fictícias">
                  <svg className="map-art" viewBox="0 0 1000 620" preserveAspectRatio="xMidYMid slice" aria-hidden="true">
                    <rect width="1000" height="620" fill="#e9f0eb" />
                    <path d="M-20 130 140 80l85 44 84-27 73 48-20 65-143 18-94 57-126-34Z" fill="#dcebdd" />
                    <path d="m630 0 118 25 57 90-34 74 43 82-80 61-134-38-33-76 38-82-27-66Z" fill="#dcebdd" />
                    <path d="M-40 490 77 415l117 10 51 82-38 100H-40Z" fill="#dcebdd" />
                    <path d="M830 410 936 355l105 80v185H870l-53-103Z" fill="#dcebdd" />
                    <path d="M-40 340c115-42 171-13 264-28s156-99 263-61 170 24 260-21 176-16 300-5" fill="none" stroke="#c8d9d4" strokeWidth="31" />
                    <path d="M-40 340c115-42 171-13 264-28s156-99 263-61 170 24 260-21 176-16 300-5" fill="none" stroke="#f8fcfa" strokeWidth="23" />
                    <g fill="none" stroke="#fff" strokeWidth="13" strokeLinecap="round"><path d="M-15 180 180 220l160-33 155 63 145-12 183 53 198-20"/><path d="M80-20 132 122l-19 120 47 109-10 126 92 162"/><path d="M285-20 310 96l-28 115 53 111-9 129 75 188"/><path d="M510-20 480 92l22 117-44 105 58 110-4 205"/><path d="M710-20 684 95l54 108-23 130 61 107-18 200"/><path d="M915-20 880 117l43 104-19 145 55 93-12 181"/><path d="M-20 260 136 286l134-22 142 56 137-14 137 52 150-17 185 50"/><path d="M-20 422 112 390l130 33 133-41 145 53 124-36 148 51 218-22"/></g>
                    <g fill="#75847e" fontFamily="system-ui,sans-serif" fontSize="15" fontWeight="600"><text x="389" y="289">CENTRO</text><text x="700" y="375">JARDIM DAS AMÉRICAS</text><text x="151" y="467">PORTO</text><text x="735" y="145">BOSQUE</text><text x="420" y="540">COXIPÓ</text></g>
                    <g fill="#899791" fontFamily="system-ui,sans-serif" fontSize="11"><text x="350" y="314">CUIABÁ · MT</text><text x="620" y="308">Av. Fernando Corrêa</text><text x="170" y="365">Av. Miguel Sutil</text></g>
                  </svg>
                  <div className="mock-marker marker-one"><span>A</span><label>Ana · agora</label></div><div className="mock-marker marker-two"><span>L</span><label>Lucas · há 2 min</label></div><div className="mock-marker marker-three"><span>B</span><label>Bia · há 8 min</label></div>
                  <div className="mock-map-controls"><button aria-label="Aproximar">+</button><button aria-label="Afastar">−</button><button aria-label="Centralizar">⌖</button></div><span className="mock-map-credit">Prévia ilustrativa · dados fictícios</span>
                </div>
              </div>
              <div className="map-card-footer"><span><span className="map-footer-icon">⌖</span> Cuiabá e região</span><span className="map-footer-update"><span className="live-dot" /> Atualização em tempo real</span></div>
            </section>
            <details className="people-panel mobile-sheet">
              <summary className="sheet-toggle"><span className="sheet-grip" /><span className="sheet-heading"><small>SEU CÍRCULO</small><strong>3 pessoas</strong></span><span className="sheet-live"><i />2 compartilhando</span><svg className="sheet-chevron" width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><path d="m6 9 6 6 6-6" /></svg></summary>
              <div className="people-panel-content">
              <div className="people-panel-header"><div><span className="section-kicker">SEU CÍRCULO</span><h2>Pessoas</h2></div><span className="people-count">3</span></div>
              <div className="people-summary"><span className="summary-number">2</span><span><strong>pessoas compartilhando</strong><small>com você neste momento</small></span></div>
              <div className="people-list">
                <article className="person-card"><span className="person-avatar" style={{ background: "#e3f2ec", color: "#187d63" }}>A</span><div className="person-info"><strong>Ana</strong><span><i className="person-status-dot" style={{ background: "#2e7d32" }} />Atualizada agora</span><small>Precisão ilustrativa: ± 8 m</small></div><button className="locate-button" aria-label="Centralizar mapa em Ana"><svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><circle cx="12" cy="12" r="8"/><circle cx="12" cy="12" r="2.5"/><path d="M12 2v2M22 12h-2M12 22v-2M2 12h2"/></svg></button></article>
                <article className="person-card"><span className="person-avatar" style={{ background: "#e3f2ec", color: "#187d63" }}>L</span><div className="person-info"><strong>Lucas</strong><span><i className="person-status-dot" style={{ background: "#2e7d32" }} />Posição recente</span><small>Atualizada há 2 min</small></div><button className="locate-button" aria-label="Centralizar mapa em Lucas"><svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><circle cx="12" cy="12" r="8"/><circle cx="12" cy="12" r="2.5"/><path d="M12 2v2M22 12h-2M12 22v-2M2 12h2"/></svg></button></article>
                <article className="person-card"><span className="person-avatar" style={{ background: "#fff1df", color: "#bd761b" }}>B</span><div className="person-info"><strong>Bia</strong><span><i className="person-status-dot" style={{ background: "#ef8d2d" }} />Pode estar atrasada</span><small>Atualizada há 8 min</small></div><button className="locate-button" aria-label="Centralizar mapa em Bia"><svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true"><circle cx="12" cy="12" r="8"/><circle cx="12" cy="12" r="2.5"/><path d="M12 2v2M22 12h-2M12 22v-2M2 12h2"/></svg></button></article>
              </div>
              <div className="map-legend"><span className="legend-title">ATUALIZAÇÃO DA POSIÇÃO</span><div><i style={{ background: "#2e7d32" }} />Recente <small>até 3 min</small></div><div><i style={{ background: "#ef6c00" }} />Atrasada <small>3–15 min</small></div><div><i style={{ background: "#757575" }} />Antiga <small>mais de 15 min</small></div></div>
              <p className="privacy-note"><span aria-hidden="true">♡</span> Você só vê quem autorizou o compartilhamento com você.</p>
            </div></details>
          </div>
        </main>
        <footer className="app-footer"><span>Família em Casa <span className="footer-separator">·</span> Sua localização, sob seu controle.</span><a href="#privacidade">Privacidade</a></footer>
      </div>
      <nav className="mobile-nav" aria-label="Prévia da navegação">{links.map((item) => <div key={item.label} className={`mobile-nav-link ${item.active ? "active" : ""}`}><span>{item.icon}</span><span>{item.label === "Mapa da família" ? "Mapa" : item.label === "Compartilhamento" ? "Compartilhar" : "Admin"}</span></div>)}</nav>
    </div>
  );
}

