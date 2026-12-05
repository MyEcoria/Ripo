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
  const pluriel = (n: number, m: string) => `${n} ${m}${n > 1 ? "s" : ""}`;
  return (
    <div className="desk">
      <TeacherBar name={user!.name} current="classe" />
      <h1 style={{ fontSize: 36, fontWeight: 800 }}>Créer une classe</h1>
      <div className="split">
        <div className="main card big">
          <label className="field">Nom de la classe
            <input value={nom} onChange={(e) => { setNom(e.target.value); setMessage(""); }} placeholder="Par exemple : 2de C" disabled={!!classeId} />
          </label>
          <div className="col" style={{ gap: 8 }}>
            <label htmlFor="email-eleve" style={{ fontWeight: 700 }}>{classeId ? "Inviter d’autres élèves par email" : "Inviter des élèves par email"}</label>
            <div className="row wrap">
              <input id="email-eleve" className="text" type="email" style={{ flex: "1 1 260px", minWidth: 0 }} value={saisie} onChange={(e) => { setSaisie(e.target.value); setErreur(""); }} onKeyDown={(e) => e.key === "Enter" && ajouter()} placeholder="prenom.nom@exemple.fr" />
              <button className="btn" style={{ background: "var(--yellow)", minHeight: 46 }} onClick={ajouter}>Ajouter</button>
            </div>
            <div className="muted">Vous pouvez coller plusieurs adresses d'un coup, séparées par une virgule ou un espace.</div>
            <div className="err" aria-live="polite">{erreur}</div>
          </div>
          <div className="col" style={{ gap: 8 }}>
            <div style={{ fontWeight: 700 }}>{nb ? pluriel(nb, "élève") + (classeId ? " invité" + (nb > 1 ? "s" : "") : " à inviter") : "Aucun élève ajouté pour l’instant"}</div>
            {nb === 0 && <div className="card" style={{ border: "2px dashed var(--ink)", background: "var(--bg)", borderRadius: 14 }}>Les élèves que vous ajoutez apparaissent ici.</div>}
            {emails.map((e, i) => (
              <div key={e} className="row between wrap" style={{ border: "2px solid var(--ink)", borderRadius: 14, padding: "6px 8px 6px 16px", background: "var(--bg)" }}>
                <div style={{ minWidth: 0 }}>
                  <div style={{ fontWeight: 700, overflowWrap: "anywhere" }}>{e}</div>
                  <div className="muted">{classeId ? "Invitation enregistrée" : "Sera invité à la création de la classe"}</div>
                </div>
                {!classeId && <button className="toggle" onClick={() => setEmails(emails.filter((_, j) => j !== i))}>Retirer</button>}
              </div>
            ))}
          </div>
        </div>
        <div className="side">
          <div style={{ fontWeight: 700 }}>L'email que recevra chaque élève</div>
          <div className="card violet" style={{ padding: 20 }}>
            <div className="small">Invitation · Français</div>
            <div style={{ fontFamily: "Bricolage Grotesque", fontWeight: 700, fontSize: 23, lineHeight: 1.2, overflowWrap: "anywhere" }}>{user!.name} vous invite à rejoindre la classe {nom.trim() || "(nom de la classe)"}</div>
            <div className="muted">Créez votre compte avec cette adresse email pour retrouver les devoirs de la classe. Si vous avez déjà un compte, vous rejoignez la classe automatiquement.</div>
          </div>
          <div className="err" aria-live="polite">{message}</div>
          {!classeId ? (
            <button className="btn yellow" onClick={creer}>{nb ? `Créer la classe et inviter ${pluriel(nb, "élève")}` : "Créer la classe"}</button>
          ) : (
            <div className="card blue">
              <b>Classe {nom} créée · {nb ? pluriel(nb, "élève") + " ajouté" + (nb > 1 ? "s" : "") : "aucun élève invité pour l’instant"}.</b>
              <div className="muted">Ajoutez d'autres adresses à tout moment. L'envoi réel des emails n'est pas branché : les élèves rejoignent la classe en s'inscrivant avec cette adresse.</div>
              <Link to="/prof" style={{ minHeight: 44, display: "flex", alignItems: "center", fontWeight: 700 }}>Retour à mes classes</Link>
              <Link to="/prof/devoir" style={{ minHeight: 44, display: "flex", alignItems: "center", fontWeight: 700 }}>Donner un devoir à cette classe</Link>
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
