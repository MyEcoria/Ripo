import { useState, type FormEvent } from "react";
import { Link, useNavigate } from "react-router-dom";
import { useAuth } from "../auth";
import { AuthFrame, isEmail } from "./AuthParts";

/** Connexion de l'espace professeur ; un compte élève est refusé avec un message (voir auth.tsx). */
export default function Connexion() {
  const { login } = useAuth();
  const nav = useNavigate();
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState("");

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    if (!isEmail(email)) return setError("Écrivez une adresse email valide.");
    if (!password) return setError("Écrivez votre mot de passe.");
    try {
      await login(email.trim(), password);
      void nav("/prof");
    } catch (err) {
      setError((err as Error).message);
    }
  };

  return (
    <AuthFrame title="Me connecter" footer={<>Pas encore de compte ? <Link to="/inscription" style={{ fontWeight: 700 }}>Créer un compte</Link></>}>
      <form className="auth-card" onSubmit={submit} noValidate>
        <label className="field">Adresse email
          <input type="email" value={email} onChange={(e) => { setEmail(e.target.value); setError(""); }} autoComplete="email" placeholder="prenom.nom@exemple.fr" />
        </label>
        <label className="field">Mot de passe
          <input type="password" value={password} onChange={(e) => { setPassword(e.target.value); setError(""); }} autoComplete="current-password" />
        </label>
        <div className="err" aria-live="polite">{error}</div>
        <button className="btn yellow" type="submit">Me connecter</button>
      </form>
    </AuthFrame>
  );
}
