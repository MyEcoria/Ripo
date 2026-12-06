import { useState, type FormEvent } from "react";
import { Link, useNavigate } from "react-router-dom";
import { useAuth } from "../auth";
import { AuthFrame, isEmail, RenvoyerConfirmation } from "./AuthParts";

/** Inscription d'un professeur (matière et établissement). */
export default function Inscription() {
  const { register } = useAuth();
  const nav = useNavigate();
  const [prenom, setPrenom] = useState("");
  const [nom, setNom] = useState("");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [matiere, setMatiere] = useState("Français");
  const [etablissement, setEtablissement] = useState("");
  const [error, setError] = useState("");
  const [enAttente, setEnAttente] = useState(false);

  /** Premier message d'erreur de saisie, ou chaîne vide si tout est valide. */
  const verifier = () => {
    if (!prenom.trim()) return "Écrivez votre prénom.";
    if (!nom.trim()) return "Écrivez votre nom.";
    if (!isEmail(email)) return "Écrivez une adresse email valide.";
    if (password.length < 8) return "Le mot de passe doit avoir au moins 8 caractères.";
    if (!matiere.trim()) return "Écrivez la matière que vous enseignez.";
    return "";
  };

  const submit = async (e: FormEvent) => {
    e.preventDefault();
    const probleme = verifier();
    if (probleme) return setError(probleme);
    try {
      const user = await register({
        first_name: prenom.trim(), last_name: nom.trim(), email: email.trim(), password, role: "teacher",
        subject: matiere.trim(), school: etablissement.trim(),
      });
      if (user) void nav("/prof"); else setEnAttente(true);
    } catch (err) {
      setError((err as Error).message);
    }
  };
  const maj = (set: (v: string) => void) => (e: { target: { value: string } }) => { set(e.target.value); setError(""); };

  if (enAttente) {
    return (
      <AuthFrame title="Vérifiez vos emails" footer={<Link to="/connexion" style={{ fontWeight: 700 }}>J’ai confirmé, me connecter</Link>}>
        <div className="auth-card">
          <div>Nous avons envoyé un lien de confirmation à <b style={{ overflowWrap: "anywhere" }}>{email.trim()}</b>.</div>
          <div className="auth-help">Ouvrez-le pour activer votre compte, puis connectez-vous. Le lien est valable 48 heures.</div>
          <RenvoyerConfirmation email={email} />
        </div>
      </AuthFrame>
    );
  }

  return (
    <AuthFrame title="Créer mon compte" footer={<>Déjà un compte ? <Link to="/connexion" style={{ fontWeight: 700 }}>Me connecter</Link></>}>
      <form className="auth-card" onSubmit={submit} noValidate>
        <div className="row wrap auth-pair">
          <label className="field">Prénom
            <input value={prenom} onChange={maj(setPrenom)} autoComplete="given-name" maxLength={60} />
          </label>
          <label className="field">Nom
            <input value={nom} onChange={maj(setNom)} autoComplete="family-name" maxLength={60} />
          </label>
        </div>
        <label className="field">Adresse email
          <input type="email" value={email} onChange={maj(setEmail)} autoComplete="email" placeholder="prenom.nom@exemple.fr" maxLength={254} />
        </label>
        <label className="field">Mot de passe
          <input type="password" value={password} onChange={maj(setPassword)} autoComplete="new-password" maxLength={128} />
          <span style={{ fontSize: 14, fontWeight: 400 }}>8 caractères minimum.</span>
        </label>
        <div className="row wrap auth-pair">
          <label className="field">Matière enseignée
            <input value={matiere} onChange={maj(setMatiere)} maxLength={60} />
          </label>
          <label className="field">Établissement
            <input value={etablissement} onChange={maj(setEtablissement)} placeholder="Nom de votre collège ou lycée" maxLength={120} />
          </label>
        </div>
        <div className="auth-help">
          Une fois inscrit, vous pourrez créer vos classes et inviter vos élèves avec leur adresse email.
        </div>
        <div className="err" aria-live="polite">{error}</div>
        <button className="btn yellow" type="submit">Créer mon compte professeur</button>
      </form>
    </AuthFrame>
  );
}
