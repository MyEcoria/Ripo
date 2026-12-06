import { useEffect, useState } from "react";
import { Link, useParams } from "react-router-dom";
import { api, inscrits as inscritsDe, post, type ClassInfo, type ClassMember } from "../api";
import { nouvellesAdresses } from "../emails";
import { Loading, TeacherBar } from "../ui";

const pluriel = (n: number, m: string) => `${n} ${m}${n > 1 ? "s" : ""}`;

const jour = (t: number | null) =>
  t ? new Date(t * 1000).toLocaleDateString("fr-FR", { day: "numeric", month: "long", year: "numeric" }) : "";
/** « le 3 décembre 2026 », ou rien si la date est inconnue (élèves d'avant l'historique). */
const le = (t: number | null) => (t ? ` le ${jour(t)}` : "");

/** Phrase qui décrit où en est l'élève dans la classe, avec les dates. */
function etatEleve(s: ClassMember): string {
  switch (s.status) {
    case "invited":
      return `Invitation envoyée${le(s.invited_at)}, pas encore acceptée dans l’app`;
    case "active": {
      const depuis = s.joined_at ? ` depuis le ${jour(s.joined_at)}` : "";
      return s.from_class ? `Arrivé de la classe ${s.from_class}${depuis}` : `Inscrit${depuis}`;
    }
    case "left":
      if (!s.removed) return `Parti${le(s.left_at)} vers la classe ${s.to_class ?? "inconnue"}`;
      return s.joined_at !== null ? `Retiré de la classe${le(s.left_at)}` : `Invitation annulée${le(s.left_at)}`;
    case "declined":
      return `A refusé l’invitation${le(s.left_at)}`;
  }
}

/** Une ligne d'élève : nom (ou adresse), état et action possible. */
function LigneEleve({ eleve, occupe, onRetirer, onReinviter }: {
  eleve: ClassMember; occupe: boolean; onRetirer: () => void; onReinviter: () => void;
}) {
  const ouvert = eleve.status === "invited" || eleve.status === "active";
  return (
    <div className="mini" style={{ opacity: ouvert ? 1 : 0.7 }}>
      <div style={{ minWidth: 0, flex: 1 }}>
        <div style={{ fontWeight: 700, overflowWrap: "anywhere" }}>{eleve.name ?? eleve.email}</div>
        <div className="muted" style={{ overflowWrap: "anywhere" }}>
          {eleve.name ? `${eleve.email} · ` : ""}{etatEleve(eleve)}
        </div>
      </div>
      {ouvert
        ? <button className="link" disabled={occupe} onClick={onRetirer}>{eleve.status === "active" ? "Retirer de la classe" : "Annuler l’invitation"}</button>
        : <button className="link" disabled={occupe} onClick={onReinviter}>Réinviter</button>}
    </div>
  );
}

/** Élèves d'une classe existante : liste et ajout de nouvelles adresses à tout moment. */
export default function ProfEleves() {
  const { id } = useParams();
  const [classe, setClasse] = useState<ClassInfo | null>(null);
  const [saisie, setSaisie] = useState("");
  const [erreur, setErreur] = useState("");
  const [message, setMessage] = useState("");
  const [envoi, setEnvoi] = useState(false);

  useEffect(() => {
    api<ClassInfo[]>("/classes")
      .then((list) => {
        const c = list.find((x) => x.id === id);
        if (c) setClasse(c); else setErreur("Classe introuvable.");
      })
      .catch((e) => setErreur(e.message));
  }, [id]);

  /** Envoie une requête qui renvoie la classe à jour ; affiche le message si elle réussit. */
  const envoyer = async (chemin: string, corps: unknown, ok: string) => {
    if (!classe || envoi) return false;
    setEnvoi(true);
    try {
      setClasse(await post<ClassInfo>(`/classes/${classe.id}/${chemin}`, corps));
      setErreur("");
      setMessage(ok);
      return true;
    } catch (e) {
      setErreur((e as Error).message);
      return false;
    } finally {
      setEnvoi(false);
    }
  };

  const ajouter = async () => {
    if (!classe) return;
    const ouverts = classe.students.filter((s) => s.status === "invited" || s.status === "active");
    const r = nouvellesAdresses(saisie, ouverts.map((s) => s.email));
    if ("erreur" in r) return setErreur(r.erreur);
    const n = r.neufs.length;
    if (await envoyer("invite", { emails: r.neufs }, `${pluriel(n, "invitation")} envoyée${n > 1 ? "s" : ""}.`)) setSaisie("");
  };

  const retirer = (s: ClassMember) => {
    const qui = s.name ?? s.email;
    const question = s.status === "active"
      ? `Retirer ${qui} de la classe ? Il ne verra plus les devoirs. Son travail déjà rendu reste dans le suivi.`
      : `Annuler l’invitation de ${qui} ?`;
    if (window.confirm(question)) void envoyer("remove", { email: s.email }, s.status === "active" ? `${qui} a été retiré de la classe.` : "Invitation annulée.");
  };

  const reinviter = (s: ClassMember) =>
    envoyer("invite", { emails: [s.email] }, `${s.name ?? s.email} est de nouveau invité.`);

  if (!classe) {
    return erreur
      ? <div className="desk"><TeacherBar /><div className="err">{erreur}</div><Link to="/prof">Retour à mes classes</Link></div>
      : <Loading />;
  }
  const inscrits = inscritsDe(classe).length;
  const invites = classe.students.filter((s) => s.status === "invited").length;
  return (
    <div className="desk">
      <TeacherBar hideOnPhone />
      <Link to="/prof" className="link-line" style={{ alignSelf: "flex-start", textDecoration: "none" }}>← Mes classes</Link>
      <h1 style={{ fontSize: 36, fontWeight: 800 }}>Élèves de la classe {classe.name}</h1>
      <div className="split flow">
        <div className="main card big flat-sm">
          <div className="col" style={{ gap: 8 }}>
            <label htmlFor="email-eleve" style={{ fontWeight: 700 }}>Ajouter des élèves par email</label>
            <div className="row wrap addrow">
              <input id="email-eleve" className="text" type="email" value={saisie} disabled={envoi}
                onChange={(e) => { setSaisie(e.target.value); setErreur(""); setMessage(""); }}
                onKeyDown={(e) => e.key === "Enter" && ajouter()} placeholder="prenom.nom@exemple.fr" />
              <button className="btn" style={{ background: "var(--yellow)", minHeight: 46 }} onClick={ajouter} disabled={envoi}>Ajouter</button>
            </div>
            <div className="muted">Vous pouvez coller plusieurs adresses d'un coup, séparées par une virgule ou un espace. L'élève reçoit un email d'invitation et l'accepte dans l'app pour rejoindre la classe.</div>
            <div className="err" aria-live="polite">{erreur}</div>
            {message && <div style={{ fontWeight: 700 }} aria-live="polite">{message}</div>}
          </div>
          <div className="col" style={{ gap: 8 }}>
            <div style={{ fontWeight: 700 }}>
              {classe.students.length ? `${pluriel(inscrits, "élève inscrit")} · ${pluriel(invites, "invitation")} en attente` : "Aucun élève dans cette classe pour l’instant"}
            </div>
            {classe.students.length === 0 && <div className="mini empty">Les élèves que vous ajoutez apparaissent ici.</div>}
            {classe.students.map((s) => (
              <LigneEleve key={s.email} eleve={s} occupe={envoi} onRetirer={() => retirer(s)} onReinviter={() => reinviter(s)} />
            ))}
          </div>
        </div>
        <div className="side">
          <div className="card blue">
            <b>Comment un élève rejoint la classe</b>
            <div className="muted">Il se connecte à l'app Ripo avec l'adresse que vous avez ajoutée et accepte l'invitation. Un élève n'est que dans une classe par matière : s'il accepte une autre classe de {classe.subject.toLowerCase()}, il quitte celle-ci et vous voyez vers quelle classe il est parti. Son travail déjà rendu reste dans le suivi.</div>
          </div>
          <Link to="/prof/devoir" className="link-line">Donner un devoir à cette classe</Link>
        </div>
      </div>
    </div>
  );
}
