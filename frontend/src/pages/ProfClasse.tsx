import { useState } from "react";
import { Link } from "react-router-dom";
import { post } from "../api";
import { useAuth } from "../auth";
import { TeacherBar } from "../ui";

const valid = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;

export default function ProfClasse() {
  const { user } = useAuth();
  const [nom, setNom] = useState("");
  const [saisie, setSaisie] = useState("");
  const [emails, setEmails] = useState<string[]>([]);
  const [erreur, setErreur] = useState("");
  const [message, setMessage] = useState("");
  const [classeId, setClasseId] = useState<string | null>(null);

  const ajouter = async () => {
    const mots = saisie.split(/[\s,;]+/).filter(Boolean);
    if (!mots.length) return setErreur("Écrivez l’adresse email d’un élève.");
    const mauvais = mots.find((m) => !valid.test(m));
    if (mauvais) return setErreur("Adresse non valide : " + mauvais);
    const connus = emails.map((m) => m.toLowerCase());
    const neufs = mots.filter((m, i) => !connus.includes(m.toLowerCase()) && mots.findIndex((x) => x.toLowerCase() === m.toLowerCase()) === i);
    if (!neufs.length) return setErreur("Cet élève est déjà dans la liste.");
    if (classeId) {
      try { await post(`/classes/${classeId}/invite`, { emails: neufs }); } catch (e) { return setErreur((e as Error).message); }
    }
    setEmails([...emails, ...neufs]);
    setSaisie("");
    setErreur("");
  };

  const creer = async () => {
    if (!nom.trim()) return setMessage("Donnez un nom à la classe avant de la créer.");
    try {
      const c = await post("/classes", { name: nom, emails });
      setClasseId(c.id);
      setMessage("");
    } catch (e) { setMessage((e as Error).message); }
  };

  const nb = emails.length;
  const nomApercu = nom.trim() || "(nom de la classe)";
  const pluriel = (n: number, m: string) => `${n} ${m}${n > 1 ? "s" : ""}`;
  return (
    <div className="desk">
      <TeacherBar hideOnPhone />
      <Link to="/prof" className="link-line only-sm" style={{ alignSelf: "flex-start", textDecoration: "none" }}>← Mes classes</Link>
      <h1 style={{ fontSize: 36, fontWeight: 800 }}>Créer une classe</h1>
      <div className="split flow">
        <div className="main card big flat-sm">
          <label className="field">Nom de la classe
            <input value={nom} onChange={(e) => { setNom(e.target.value); setMessage(""); }} placeholder="Par exemple : 2de C" disabled={!!classeId} />
          </label>
          <div className="col" style={{ gap: 8 }}>
            <label htmlFor="email-eleve" style={{ fontWeight: 700 }}>{classeId ? "Inviter d’autres élèves par email" : "Inviter des élèves par email"}</label>
            <div className="row wrap addrow">
              <input id="email-eleve" className="text" type="email" value={saisie} onChange={(e) => { setSaisie(e.target.value); setErreur(""); }} onKeyDown={(e) => e.key === "Enter" && ajouter()} placeholder="prenom.nom@exemple.fr" />
              <button className="btn" style={{ background: "var(--yellow)", minHeight: 46 }} onClick={ajouter}><span className="only-lg">Ajouter</span><span className="only-sm">Ajouter cet élève</span></button>
            </div>
            <div className="muted">Vous pouvez coller plusieurs adresses <span className="only-lg">d'un coup, </span>séparées par une virgule ou un espace.</div>
            <div className="err" aria-live="polite">{erreur}</div>
          </div>
          <div className="col" style={{ gap: 8 }}>
            <div style={{ fontWeight: 700 }}>{nb ? pluriel(nb, "élève") + (classeId ? " invité" + (nb > 1 ? "s" : "") : " à inviter") : "Aucun élève ajouté pour l’instant"}</div>
            {nb === 0 && <div className="mini empty">Les élèves que vous ajoutez apparaissent ici.</div>}
            {emails.map((e, i) => (
              <div key={e} className="mini">
                <div style={{ minWidth: 0 }}>
                  <div style={{ fontWeight: 700, overflowWrap: "anywhere" }}>{e}</div>
                  <div className="muted">{classeId ? "Invitation envoyée" : "Sera invité à la création de la classe"}</div>
                </div>
                {!classeId && <button className="toggle" onClick={() => setEmails(emails.filter((_, j) => j !== i))}>Retirer</button>}
              </div>
            ))}
          </div>
        </div>
        <div className="side">
          <div className="o-prev" style={{ fontWeight: 700 }}>L'email que recevra chaque élève</div>
          <div className="card violet o-prev" style={{ padding: 20 }}>
            <div className="small">Invitation · {user!.subject}</div>
            <div style={{ fontFamily: "Bricolage Grotesque", fontWeight: 700, fontSize: 23, lineHeight: 1.2, overflowWrap: "anywhere" }}>{user!.name} vous invite à rejoindre la classe {nomApercu}</div>
            <div className="muted">Créez votre compte avec cette adresse email pour retrouver les devoirs de la classe. Si vous avez déjà un compte, vous rejoignez la classe automatiquement.</div>
            <Link to="/inscription" className="btn flat" style={{ alignSelf: "flex-start", minHeight: 44, borderRadius: 12, background: "var(--yellow)" }}>Créer mon compte élève</Link>
          </div>
          <div className="err o-act" aria-live="polite">{message}</div>
          {!classeId ? (
            <button className="btn yellow o-act" onClick={creer}>{nb ? `Créer la classe et inviter ${pluriel(nb, "élève")}` : "Créer la classe"}</button>
          ) : (
            <div className="card blue o-act">
              <b>Classe {nom.trim()} créée · {nb ? pluriel(nb, "invitation") + " envoyée" + (nb > 1 ? "s" : "") : "aucun élève invité pour l’instant"}.</b>
              <div className="muted">Ajoutez d'autres adresses à tout moment : chaque nouvelle invitation part tout de suite.</div>
              <Link to="/prof" className="link-line">Retour à mes classes</Link>
              <Link to="/prof/devoir" className="link-line only-lg">Donner un devoir à cette classe</Link>
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
