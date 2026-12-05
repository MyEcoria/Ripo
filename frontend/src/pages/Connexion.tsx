import { useState, type FormEvent } from "react";
import { Link, useNavigate } from "react-router-dom";
import { useAuth } from "../auth";
import { AuthHero, Ripo } from "../ui";

export default function Connexion() {
  const { login } = useAuth();
  const nav = useNavigate();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState("");

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    try {
      const u = await login(email, password);
      nav(u.role === "teacher" ? "/prof" : "/eleve");
    } catch (err) {
      setError((err as Error).message);
    }
  };

  return (
    <div className="auth-shell">
    <AuthHero />
    <form className="auth" onSubmit={submit}>
      <div className="row"><Ripo size={72} /><h1 style={{ fontSize: 30 }}>Défi puis réplique</h1></div>
      <h2>Connexion</h2>
      <label className="field">Email
        <input type="email" value={email} onChange={(e) => setEmail(e.target.value)} autoComplete="email" required />
      </label>
      <label className="field">Mot de passe
        <input type="password" value={password} onChange={(e) => setPassword(e.target.value)} autoComplete="current-password" required />
      </label>
      <div className="err" aria-live="polite">{error}</div>
      <button className="btn yellow" type="submit">Me connecter</button>
      <Link to="/inscription">Pas encore de compte ? Je m'inscris</Link>
      <div className="muted">Démo : eleve@ripo.app ou prof@ripo.app, mot de passe demo1234.</div>
    </form>
    </div>
  );
}
