import { useEffect, useState } from "react";
import { Link, useParams } from "react-router-dom";
import { api, type Assignment } from "../api";
import { Loading, TeacherBar } from "../ui";

const niveau = (c: number | null) => (c === null ? "Pas assez de données" : c >= 75 ? "Élevée" : c >= 50 ? "Moyenne" : "Faible");
const couleur = (c: number | null) => (c === null ? "#E4DEFF" : c >= 75 ? "#5B3DF5" : c >= 50 ? "#FFB02E" : "#FF9DBB");

export default function Suivi() {
  const { id } = useParams();
  const [d, setD] = useState<any>(null);
  const [devoirs, setDevoirs] = useState<Assignment[]>([]);
  const [error, setError] = useState("");

  useEffect(() => {
    api(`/assignments/${id}/tracking`).then(setD).catch((e) => setError(e.message));
  }, [id]);
  useEffect(() => { api<Assignment[]>("/assignments").then(setDevoirs); }, []);
  if (error) return <div className="desk"><TeacherBar /><div className="err">{error}</div><Link to="/prof">Retour</Link></div>;
  if (!d) return <Loading />;
  const s = d.stats;

  return (
    <div className="desk">
      <TeacherBar />
      <h1 style={{ fontSize: 36, fontWeight: 800 }}>Où en est la classe ?</h1>
      <div className="tabs-row" role="group" aria-label="Devoirs de la classe">
        {devoirs.filter((x) => x.class_id === d.assignment.class_id).map((x) => (
          <Link key={x.id} to={`/prof/suivi/${x.id}`} className={`toggle plain ${x.id === id ? "on" : ""}`} aria-current={x.id === id ? "page" : undefined} style={{ display: "flex", alignItems: "center", textDecoration: "none" }}>{x.kind} · {x.title}</Link>
        ))}
      </div>
      <div className="stats">
        <div className="stat"><b>{s.copies} / {s.students}</b>copies reçues</div>
        <div className="stat"><b>{s.duels_done}</b>défis terminés</div>
        <div className="stat"><b>{s.hunts_done}</b>chasses terminées</div>
        <div className="stat"><b>{s.avg_confidence === null ? "—" : s.avg_confidence + " %"}</b>confiance moyenne ({s.evaluated} élève{s.evaluated > 1 ? "s" : ""} évalué{s.evaluated > 1 ? "s" : ""})</div>
      </div>
      <div className="card violet" style={{ padding: 22, boxShadow: "none" }}>
        <div style={{ fontFamily: "Bricolage Grotesque", fontWeight: 700, fontSize: 22 }}>Là où la classe bloque</div>
        {d.blocks.length ? d.blocks.map((b: string) => <div key={b} style={{ fontSize: 16, lineHeight: 1.45 }}>{b}</div>) : <div>Pas encore assez d’erreurs pour dégager une tendance.</div>}
      </div>
      <div className="card" style={{ overflowX: "auto", borderRadius: 22, padding: "8px 20px" }}>
        <table>
          <thead>
            <tr>
              <th>Élève</th><th>Copie</th><th>Répliques</th><th>Erreurs trouvées</th>
              <th>Confiance<div style={{ fontSize: 12, fontWeight: 400 }}>probabilité de connaître le devoir</div></th>
              <th>À regarder</th>
            </tr>
          </thead>
          <tbody>
            {d.students.map((e: any) => (
              <tr key={e.email}>
                <td style={{ fontWeight: 700 }}>{e.name}</td><td>{e.copy}</td><td>{e.replies}</td><td>{e.errors}</td>
                <td>
                  <div className="col" style={{ gap: 6, minWidth: 150 }}>
                    <div className="row" style={{ alignItems: "baseline" }}>
                      <span style={{ fontFamily: "Bricolage Grotesque", fontWeight: 800, fontSize: 18 }}>{e.confidence === null ? "—" : e.confidence + " %"}</span>
                      <span style={{ fontSize: 13 }}>{niveau(e.confidence)}</span>
                    </div>
                    <div className="bar" style={{ height: 8 }}><span style={{ width: `${e.confidence ?? 0}%`, background: couleur(e.confidence) }} /></div>
                  </div>
                </td>
                <td>{e.note}</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>
      <div className="muted" style={{ maxWidth: 900 }}>
        Confiance : probabilité estimée que l'élève connaisse son devoir, d'après ses répliques, les erreurs trouvées et son temps de réponse. Elle reste vide tant que l'élève n'a pas assez joué.
      </div>
      <div className="muted">Les signaux aident à choisir avec qui discuter ; ils ne prouvent pas une triche.</div>
    </div>
  );
}
