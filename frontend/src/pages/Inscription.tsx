import { useState, type FormEvent } from "react";
import { Link, useNavigate } from "react-router-dom";
import { useAuth } from "../auth";
import { AuthHero, Ripo } from "../ui";

export default function Inscription() {
  const { register } = useAuth();
  const nav = useNavigate();
  const [role, setRole] = useState<"student" | "teacher">("student");
  const [name, setName] = useState("");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState("");

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    try {
      const u = await register({ name, email, password, role });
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
      <h2>Inscription</h2>
      <div className="tabs" role="group" aria-label="Je suis">
        <button type="button" className={role === "student" ? "on" : ""} aria-pressed={role === "student"} onClick={() => setRole("student")}>Élève</button>
        <button type="button" className={role === "teacher" ? "on" : ""} aria-pressed={role === "teacher"} onClick={() => setRole("teacher")}>Professeur</button>
      </div>
      <label className="field">Prénom et nom
        <input value={name} onChange={(e) => setName(e.target.value)} autoComplete="name" required />
      </label>
      <label className="field">Email
        <input type="email" value={email} onChange={(e) => setEmail(e.target.value)} autoComplete="email" required />
      </label>
      {role === "student" && <div className="muted">Utilise l'adresse que ton professeur a saisie pour t'inviter : tu retrouveras ta classe automatiquement.</div>}
      <label className="field">Mot de passe
        <input type="password" value={password} onChange={(e) => setPassword(e.target.value)} autoComplete="new-password" minLength={6} required />
      </label>
      <div className="err" aria-live="polite">{error}</div>
      <button className="btn yellow" type="submit">Créer mon compte</button>
      <Link to="/connexion">J'ai déjà un compte</Link>
    </form>
    </div>
  );
}
