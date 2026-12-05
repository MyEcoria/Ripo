import { useEffect, useState } from "react";
import { Link } from "react-router-dom";
import { api, formatDate, type Assignment, type ClassInfo } from "../api";
import { useAuth } from "../auth";
import { Loading, TeacherBar } from "../ui";

export default function ProfProfil() {
  const { user, logout } = useAuth();
  const [classes, setClasses] = useState<ClassInfo[] | null>(null);
  const [devoirs, setDevoirs] = useState<Assignment[]>([]);
  const [error, setError] = useState("");

  useEffect(() => {
    api<ClassInfo[]>("/classes").then(setClasses).catch((e) => setError(e.message));
    api<Assignment[]>("/assignments").then(setDevoirs).catch((e) => setError(e.message));
  }, []);
  if (error && user) return <div className="desk"><TeacherBar name={user.name} current="accueil" /><div className="err">{error}</div></div>;
  if (!classes || !user) return <Loading />;

  return (
    <div className="desk">
      <TeacherBar name={user.name} current="accueil" />
      <h1 style={{ fontSize: 36, fontWeight: 800 }}>Mon espace</h1>
      <div className="split">
        <div className="main col" style={{ gap: 14 }}>
          <h2>Mes devoirs</h2>
          {devoirs.length === 0 && <div className="card">Aucun devoir pour l’instant.</div>}
          {[...new Set(devoirs.map((d) => d.class_name))].map((cn) => (
            <div key={cn} className="col" style={{ gap: 10 }}>
              <h3 style={{ margin: "8px 0 0" }}>{cn}</h3>
              {devoirs.filter((d) => d.class_name === cn).map((d) => (
                <Link key={d.id} to={`/prof/suivi/${d.id}`} className="card">
                  <div className="small">{d.kind} · {formatDate(d.due)}</div>
                  <div style={{ fontWeight: 700, fontSize: 17 }}>{d.title}</div>
                  <div className="small" style={{ fontWeight: 400 }}>Voir où en est la classe →</div>
                </Link>
              ))}
            </div>
          ))}
        </div>
        <div className="side">
          <h2>Mes classes</h2>
          {classes.length === 0 && <div className="card">Crée ta première classe pour inviter tes élèves.</div>}
          {classes.map((c) => (
            <div key={c.id} className="card">
              <div style={{ fontWeight: 700, fontSize: 18 }}>{c.name}</div>
              <div className="muted">{c.students.length} élève{c.students.length > 1 ? "s" : ""} · {c.students.filter((s) => s.joined).length} inscrit{c.students.filter((s) => s.joined).length > 1 ? "s" : ""}</div>
            </div>
          ))}
          <Link className="btn" to="/prof/classe">+ Créer une classe</Link>
          <Link className="btn yellow" to="/prof/devoir">Donner un devoir</Link>
          <button className="link" onClick={logout}>Me déconnecter</button>
        </div>
      </div>
    </div>
  );
}
