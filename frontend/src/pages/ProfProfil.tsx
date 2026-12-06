import { useEffect, useState } from "react";
import { Link } from "react-router-dom";
import { api, inscrits, type Assignment, type ClassInfo } from "../api";
import { useAuth } from "../auth";
import { Loading, TeacherBar } from "../ui";

const plural = (n: number, mot: string) => `${n} ${mot}${n > 1 ? "s" : ""}`;
/** « de » ou « d' » selon la première lettre de la matière. */
const de = (matiere: string) => (/^[aeiouyhéèêàâîôû]/i.test(matiere) ? "d’" : "de ");

/** Devoir à suivre pour une classe : le prochain en cours, sinon le dernier rendu. */
function devoirASuivre(devoirs: Assignment[], classId: string, today: string) {
  const liste = devoirs.filter((d) => d.class_id === classId);
  return liste.find((d) => d.due >= today) ?? liste[liste.length - 1];
}

/** Ligne de résumé d'une classe : élèves et devoirs en cours. */
function resume(c: ClassInfo, enCours: number) {
  return `${plural(inscrits(c).length, "élève")} · ${enCours ? plural(enCours, "devoir") + " en cours" : "aucun devoir en cours"}`;
}

/** Profil du professeur : présentation, liste de ses classes et accès au suivi. */
export default function ProfProfil() {
  const { user, logout } = useAuth();
  const [classes, setClasses] = useState<ClassInfo[] | null>(null);
  const [devoirs, setDevoirs] = useState<Assignment[] | null>(null);
  const [error, setError] = useState("");

  useEffect(() => {
    api<ClassInfo[]>("/classes").then(setClasses).catch((e) => setError(e.message));
    api<Assignment[]>("/assignments").then(setDevoirs).catch((e) => setError(e.message));
  }, []);
  if (error) return <div className="desk"><TeacherBar current="profil" /><div className="err">{error}</div></div>;
  if (!classes || !devoirs || !user) return <Loading />;

  const today = new Date().toISOString().slice(0, 10);
  const matiere = user.subject.toLowerCase();
  const titre = /^mme\b/i.test(user.name) ? "Professeure" : "Professeur";

  return (
    <div className="desk">
      <TeacherBar current="profil" />
      <div className="prof-hero">
        <div className="avatar" aria-hidden="true">{user.name.charAt(0).toUpperCase()}</div>
        <div className="col" style={{ gap: 6 }}>
          <h1 style={{ fontSize: 36, fontWeight: 800 }}>{user.name}</h1>
          <div style={{ fontSize: 18, fontWeight: 700 }}>{titre} {de(matiere)}{matiere}</div>
          <div style={{ fontSize: 15 }}>Tous les devoirs créés ici sont des devoirs {de(matiere)}{matiere}.</div>
        </div>
      </div>
      <div className="row wrap between" style={{ gap: 12 }}>
        <h2 style={{ fontSize: 26, fontWeight: 800 }}>Mes classes</h2>
        <Link className="btn flat" to="/prof/classe" style={{ minHeight: 44, borderRadius: 12, background: "var(--yellow)" }}>+ Créer une classe</Link>
      </div>
      {classes.length === 0 && <div className="card">Créez votre première classe pour inviter vos élèves.</div>}
      <div className="class-grid">
        {classes.map((c) => {
          const suivi = devoirASuivre(devoirs, c.id, today);
          const enCours = devoirs.filter((d) => d.class_id === c.id && d.due >= today).length;
          return (
            <div key={c.id} className="class-card">
              <div className="name">{c.name}</div>
              <div style={{ fontSize: 15 }}>{resume(c, enCours)}</div>
              <Link to={`/prof/classe/${c.id}`}>{c.students.length ? "Voir et ajouter des élèves" : "Ajouter des élèves"}</Link>
              {suivi ? <Link to={`/prof/suivi/${suivi.id}`}>Voir le suivi</Link> : <Link to="/prof/devoir">Donner un devoir à cette classe</Link>}
            </div>
          );
        })}
      </div>
      <Link className="btn yellow" to="/prof/devoir" style={{ alignSelf: "flex-start", padding: "0 28px" }}>Donner un nouveau devoir</Link>
      <button className="link" style={{ alignSelf: "flex-start" }} onClick={logout}>Me déconnecter</button>
    </div>
  );
}
