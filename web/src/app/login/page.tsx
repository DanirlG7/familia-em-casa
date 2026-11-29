"use client";
import { createUserWithEmailAndPassword, sendPasswordResetEmail, signInWithEmailAndPassword, updateProfile } from "firebase/auth";
import { ref, set } from "firebase/database";
import Link from "next/link";
import { useRouter } from "next/navigation";
import { FormEvent, useEffect, useState } from "react";
import { fb } from "@/lib/firebaseClient";
import { useAuthUser } from "@/lib/useAuthUser";

type Mode = "login" | "register";

function traduzir(code: string): string {
  switch (code) {
    case "auth/invalid-email": return "E-mail inválido.";
    case "auth/user-disabled": return "Esta conta foi desativada.";
    case "auth/user-not-found":
    case "auth/wrong-password":
    case "auth/invalid-credential": return "E-mail ou senha incorretos.";
    case "auth/email-already-in-use": return "Este e-mail já está cadastrado. Entre com sua conta ou recupere a senha.";
    case "auth/weak-password": return "Use uma senha com pelo menos 8 caracteres.";
    case "auth/too-many-requests": return "Muitas tentativas. Aguarde um pouco.";
    case "auth/network-request-failed": return "Sem conexão. Verifique sua internet.";
    default: return "Não foi possível concluir. Tente novamente.";
  }
}

export default function LoginPage() {
  const router = useRouter();
  const { user } = useAuthUser();
  const [mode, setMode] = useState<Mode>("login");
  const [nome, setNome] = useState("");
  const [email, setEmail] = useState("");
  const [senha, setSenha] = useState("");
  const [confirmacao, setConfirmacao] = useState("");
  const [adulto, setAdulto] = useState(false);
  const [ciente, setCiente] = useState(false);
  const [erro, setErro] = useState<string | null>(null);
  const [info, setInfo] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    if (user) router.replace("/dashboard");
  }, [user, router]);

  function mudarModo(next: Mode) {
    setMode(next);
    setErro(null);
    setInfo(null);
  }

  async function enviar(e: FormEvent) {
    e.preventDefault();
    setBusy(true);
    setErro(null);
    setInfo(null);
    try {
      const { auth, db } = fb();
      if (mode === "login") {
        await signInWithEmailAndPassword(auth, email.trim(), senha);
      } else {
        const nomeLimpo = nome.trim();
        if (nomeLimpo.length < 2 || nomeLimpo.length > 60) {
          setErro("Informe seu nome (de 2 a 60 caracteres).");
          return;
        }
        if (senha.length < 8) {
          setErro("Use uma senha com pelo menos 8 caracteres.");
          return;
        }
        if (senha !== confirmacao) {
          setErro("As senhas não conferem.");
          return;
        }
        if (!adulto || !ciente) {
          setErro("Marque as duas confirmações para criar sua conta.");
          return;
        }
        const credential = await createUserWithEmailAndPassword(auth, email.trim(), senha);
        await updateProfile(credential.user, { displayName: nomeLimpo });
        await Promise.all([
          set(ref(db, `users/${credential.user.uid}`), { nome: nomeLimpo }),
          set(ref(db, `sharing/${credential.user.uid}`), { status: "encerrado" }),
        ]);
      }
      router.replace("/dashboard");
    } catch (err) {
      setErro(traduzir((err as { code?: string }).code ?? ""));
    } finally {
      setBusy(false);
    }
  }

  async function esqueci() {
    setErro(null);
    setInfo(null);
    if (!email.includes("@")) return setErro("Digite seu e-mail acima.");
    try {
      await sendPasswordResetEmail(fb().auth, email.trim());
    } catch {
      /* não revela se o e-mail existe */
    }
    setInfo("Se houver uma conta com esse e-mail, enviaremos o link de recuperação.");
  }

  return (
    <main className="auth-layout">
      <section className="auth-welcome">
        <Link href="/login" className="auth-brand"><span className="brand-mark">⌂</span><span><strong>Família</strong><small>em casa</small></span></Link>
        <div className="auth-welcome-copy"><span className="auth-kicker">CUIDADO QUE APROXIMA</span><h1>Mais perto,<br /><em>mesmo de longe.</em></h1><p>Um espaço privado para sua família compartilhar localização com cuidado, escolha e tranquilidade.</p></div>
        <div className="auth-family-card"><div className="auth-avatar-stack"><span>A</span><span>L</span><span>B</span><i>+</i></div><div><strong>Seu círculo, do seu jeito</strong><small>Você escolhe quem pode ver.</small></div><span className="auth-heart">♡</span></div>
        <p className="auth-privacy-note"><span>✦</span> O compartilhamento começa e termina sob seu controle.</p>
      </section>
      <section className="card login">
        <span className="login-secure"><i />Acesso protegido</span>
        <h2>{mode === "login" ? "Bem-vindo de volta" : "Crie sua conta"}</h2>
        <p className="muted">{mode === "login" ? "Entre com sua conta do app ou crie uma nova." : "Crie sua conta para começar."}</p>
      <form onSubmit={enviar}>
        {mode === "register" && <>
          <label htmlFor="nome">Nome (como sua família verá)</label>
          <input id="nome" autoComplete="name" value={nome} onChange={(e) => setNome(e.target.value)} required maxLength={60} />
        </>}
        <label htmlFor="email">E-mail</label>
        <input id="email" type="email" autoComplete="email" value={email} onChange={(e) => setEmail(e.target.value)} required />
        <label htmlFor="senha">Senha{mode === "register" ? " (mín. 8 caracteres)" : ""}</label>
        <input id="senha" type="password" autoComplete={mode === "login" ? "current-password" : "new-password"} value={senha} onChange={(e) => setSenha(e.target.value)} required minLength={mode === "register" ? 8 : undefined} />
        {mode === "register" && <>
          <label htmlFor="confirmacao">Repita a senha</label>
          <input id="confirmacao" type="password" autoComplete="new-password" value={confirmacao} onChange={(e) => setConfirmacao(e.target.value)} required />
          <label className="consent" style={{ display: "flex", alignItems: "flex-start", gap: 8 }}><input style={{ width: "auto", flex: "none", marginTop: 4 }} type="checkbox" checked={adulto} onChange={(e) => setAdulto(e.target.checked)} /> Tenho 18 anos ou mais.</label>
          <label className="consent" style={{ display: "flex", alignItems: "flex-start", gap: 8 }}><input style={{ width: "auto", flex: "none", marginTop: 4 }} type="checkbox" checked={ciente} onChange={(e) => setCiente(e.target.checked)} /> Entendo que minha localização só será compartilhada quando eu ativar. Quem administra a hospedagem e o banco pode ter acesso técnico aos dados guardados. O app não é um serviço de emergência. <Link href="/privacidade" target="_blank">Ler privacidade</Link></label>
        </>}
        {erro && <p className="error" role="alert">{erro}</p>}
        {info && <p className="muted" role="status">{info}</p>}
        <p><button className="primary" disabled={busy} type="submit">{busy ? "Aguarde…" : mode === "login" ? "Entrar" : "Criar conta"}</button></p>
      </form>
      {mode === "login" ? <p><button className="link" type="button" onClick={esqueci}>Esqueci minha senha</button></p> : null}
      <p className="muted account-switch">{mode === "login" ? "Ainda não tem conta? " : "Já tem uma conta? "}<button className="link" type="button" onClick={() => mudarModo(mode === "login" ? "register" : "login")}>{mode === "login" ? "Criar conta" : "Entrar"}</button></p>
      <p className="login-privacy">Ao continuar, você confirma que leu nossas <Link href="/privacidade" target="_blank">informações de privacidade</Link>.</p>
      </section>
    </main>
  );
}


