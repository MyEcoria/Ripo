import { useEffect, useState } from "react";
import { Link, useParams } from "react-router-dom";
import { api, post, type ClassInfo } from "../api";
import { nouvellesAdresses } from "../emails";
import { Loading, TeacherBar } from "../ui";

const pluriel = (n: number, m: string) => `${n} ${m}${n > 1 ? "s" : ""}`;

/** Une ligne d'élève : nom (ou adresse) et état de l'invitation. */
function LigneEleve({ eleve }: { eleve: ClassInfo["students"][number] }) {
  return (
    <div className="mini">
      <div style={{ minWidth: 0 }}>
        <div style={{ fontWeight: 700, overflowWrap: "anywhere" }}>{eleve.name ?? eleve.email}</div>
        <div className="muted" style={{ overflowWrap: "anywhere" }}>
          {eleve.joined ? `${eleve.email} · inscrit` : "Invitation en attente : l’élève n’a pas encore créé son compte"}
        </div>
      </div>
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

  const ajouter = async () => {
    if (!classe || envoi) return;
    const r = nouvellesAdresses(saisie, classe.students.map((s) => s.email));
    if ("erreur" in r) return setErreur(r.erreur);
    setEnvoi(true);
    try {
      setClasse(await post<ClassInfo>(`/classes/${classe.id}/invite`, { emails: r.neufs }));
      setSaisie("");
      setErreur("");
      setMessage(`${pluriel(r.neufs.length, "élève")} ajouté${r.neufs.length > 1 ? "s" : ""} à la classe.`);
    } catch (e) {
      setErreur((e as Error).message);
    }
    setEnvoi(false);
  };

  if (!classe) {
    return erreur
      ? <div className="desk"><TeacherBar /><div className="err">{erreur}</div><Link to="/prof">Retour à mes classes</Link></div>
      : <Loading />;
  }
  const inscrits = classe.students.filter((s) => s.joined).length;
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
            <div className="muted">Vous pouvez coller plusieurs adresses d'un coup, séparées par une virgule ou un espace. L'élève rejoint la classe en créant son compte dans l'app avec cette adresse.</div>
            <div className="err" aria-live="polite">{erreur}</div>
            {message && <div style={{ fontWeight: 700 }} aria-live="polite">{message}</div>}
          </div>
          <div className="col" style={{ gap: 8 }}>
            <div style={{ fontWeight: 700 }}>
              {classe.students.length ? `${pluriel(classe.students.length, "élève")} · ${pluriel(inscrits, "inscrit")}` : "Aucun élève dans cette classe pour l’instant"}
            </div>
            {classe.students.length === 0 && <div className="mini empty">Les élèves que vous ajoutez apparaissent ici.</div>}
            {classe.students.map((s) => <LigneEleve key={s.email} eleve={s} />)}
          </div>
        </div>
        <div className="side">
          <div className="card blue">
            <b>Comment un élève rejoint la classe</b>
            <div className="muted">Il installe l'app Ripo et crée son compte avec l'adresse que vous avez ajoutée. S'il a déjà un compte avec cette adresse, il voit tout de suite les devoirs de la classe.</div>
          </div>
          <Link to="/prof/devoir" className="link-line">Donner un devoir à cette classe</Link>
        </div>
      </div>
    </div>
  );
}
