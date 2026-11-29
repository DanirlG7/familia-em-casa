import Link from "next/link";

export const metadata = { title: "Privacidade — Família em Casa" };

export default function Privacidade() {
  return (
    <main>
      <section className="card">
        <h1>Privacidade</h1>
        <ul>
          <li>Só compartilho minha localização quando eu mesmo(a) aceito e inicio no app.</li>
          <li>Eu escolho quem vê; posso pausar, encerrar ou remover alguém a qualquer momento.</li>
          <li>O sistema guarda somente a minha posição ATUAL (sem histórico). Ao pausar ou encerrar, ela é apagada.</li>
          <li>A localização da minha casa fica guardada só para mim.</li>
          <li>
            Quem administra a hospedagem (Vercel) e o banco de dados (Firebase) pode ter acesso técnico aos dados
            guardados. A tela de administração do painel não exibe posições.
          </li>
          <li>A localização pode atrasar ou falhar (bateria, sinal, permissões). Este app NÃO é um serviço de emergência.</li>
          <li>Somente adultos (18+).</li>
        </ul>
        <p><Link href="/dashboard">Voltar</Link></p>
      </section>
    </main>
  );
}
