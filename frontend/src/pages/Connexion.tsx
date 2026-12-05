import { useState, type FormEvent } from "react";
import { Link, useNavigate } from "react-router-dom";
import { useAuth } from "../auth";
import { AuthFrame, isEmail, RoleToggle, type Role } from "./AuthParts";

/** Connexion : le rôle choisi n'est qu'indicatif, on route selon le vrai rôle du compte. */
export default function Connexion() {
  const { login } = useAuth();
  const nav = useNavigate();
  const [role, setRole] = useState<Role>("student");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState("");

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    if (!isEmail(email)) return setError("Écrivez une adresse email valide.");
    if (!password) return setError("Écrivez votre mot de passe.");
    try {
      const u = await login(email.trim(), password);
      nav(u.role === "teacher" ? "/prof" : "/eleve");
    } catch (err) {
      setError((err as Error).message);
    }
  };

  return (
    <AuthFrame title="Me connecter" footer={<>Pas encore de compte ? <Link to="/inscription" style={{ fontWeight: 700 }}>Créer un compte</Link></>}>
      <form className="auth-card" onSubmit={submit} noValidate>
        <RoleToggle role={role} onChange={(r) => { setRole(r); setError(""); }} />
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
