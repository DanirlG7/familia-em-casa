"use client";
import { useEffect, useState } from "react";
import { PONTO_OS_URLS, type BusPanel } from "@/lib/transit";

interface Props {
  open: boolean;
  initialPanel: BusPanel;
  contextLabel?: string;
  onClose: () => void;
}

const TABS: { id: BusPanel; label: string }[] = [
  { id: "live", label: "Frota" },
  { id: "linhas", label: "Linhas" },
  { id: "pontos", label: "Pontos e horários" },
];

/** Painel embutido para consultar rotas, horários e ônibus ao vivo do Ponto.OS sem sair do app. */
export default function BusLiveDrawer({ open, initialPanel, contextLabel, onClose }: Props) {
  const [panel, setPanel] = useState<BusPanel>(initialPanel);
  const [loading, setLoading] = useState(true);

  useEffect(() => {
    if (open) {
      setPanel(initialPanel);
      setLoading(true);
    }
  }, [open, initialPanel]);

  useEffect(() => {
    if (!open) return;
    const onKeyDown = (event: KeyboardEvent) => {
      if (event.key === "Escape") onClose();
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [open, onClose]);

  if (!open) return null;

  const selectPanel = (next: BusPanel) => {
    if (next !== panel) setLoading(true);
    setPanel(next);
  };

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
            {contextLabel && <small>{contextLabel}</small>}
          </div>
          <button
            type="button"
            className="bus-drawer-close"
            onClick={onClose}
            aria-label="Fechar painel de ônibus"
          >
            ✕
          </button>
        </header>

        <div className="bus-drawer-tabs" role="tablist" aria-label="Visualização de ônibus">
          {TABS.map((tab) => (
            <button
              key={tab.id}
              type="button"
              role="tab"
              aria-selected={panel === tab.id}
              className={panel === tab.id ? "active" : ""}
              onClick={() => selectPanel(tab.id)}
            >
              {tab.label}
            </button>
          ))}
        </div>

        <div className="bus-drawer-body">
          {loading && (
            <div className="bus-drawer-loading" aria-live="polite">
              Carregando telemetria ao vivo…
            </div>
          )}
          <iframe
            key={panel}
            src={PONTO_OS_URLS[panel]}
            title="Ponto.OS — Ônibus ao vivo"
            className="bus-drawer-iframe"
            allow="geolocation"
            onLoad={() => setLoading(false)}
          />
        </div>

        <footer className="bus-drawer-footer">
          <span>Dados ao vivo via Ponto.OS — exibido dentro do Família em Casa</span>
        </footer>
      </aside>
    </div>
  );
}
