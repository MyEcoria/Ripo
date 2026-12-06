import { useState, type FormEvent } from "react";
import { Link, useNavigate, useSearchParams } from "react-router-dom";
import { useAuth } from "../auth";
import { ApiError } from "../api";
import { AuthFrame, isEmail, RenvoyerConfirmation } from "./AuthParts";

/** Connexion de l'espace professeur ; un compte élève est refusé avec un message (voir auth.tsx). */
export default function Connexion() {
  const { login } = useAuth();
  const nav = useNavigate();
  const [params] = useSearchParams();
  const lien = params.get("confirmer") ?? undefined;
  const [email, setEmail] = useState(params.get("email") ?? "");
  const [password, setPassword] = useState("");
  const [error, setError] = useState("");
  const [nonConfirme, setNonConfirme] = useState(false);

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    if (!isEmail(email)) return setError("Écrivez une adresse email valide.");
    if (!password) return setError("Écrivez votre mot de passe.");
    try {
      await login(email.trim(), password, lien);
      void nav("/prof");
    } catch (err) {
      setError((err as Error).message);
      setNonConfirme(err instanceof ApiError && err.status === 403);
    }
  };

  return (
    <AuthFrame title="Me connecter" footer={<>Pas encore de compte ? <Link to="/inscription" style={{ fontWeight: 700 }}>Créer un compte</Link></>}>
      <form className="auth-card" onSubmit={submit} noValidate>
        {lien && <div className="auth-help" style={{ fontWeight: 700 }}>Adresse vérifiée : connectez-vous pour activer votre compte.</div>}
        <label className="field">Adresse email
          <input type="email" value={email} onChange={(e) => { setEmail(e.target.value); setError(""); setNonConfirme(false); }} autoComplete="email" placeholder="prenom.nom@exemple.fr" />
        </label>
        <label className="field">Mot de passe
          <input type="password" value={password} onChange={(e) => { setPassword(e.target.value); setError(""); }} autoComplete="current-password" />
        </label>
        <div className="err" aria-live="polite">{error}</div>
        {nonConfirme && <RenvoyerConfirmation email={email} />}
        <button className="btn yellow" type="submit">Me connecter</button>
      </form>
    </AuthFrame>
  );
}
