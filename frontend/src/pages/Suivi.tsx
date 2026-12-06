import { Fragment, useEffect, useState } from "react";
import { Link, useParams } from "react-router-dom";
import { api, type Assignment } from "../api";
import { Loading, TeacherBar } from "../ui";

const niveau = (c: number | null) => (c === null ? "Pas assez de données" : c >= 75 ? "Élevée" : c >= 50 ? "Moyenne" : "Faible");
const couleur = (c: number | null) => (c === null ? "#E4DEFF" : c >= 75 ? "#5B3DF5" : c >= 50 ? "#FFB02E" : "#FF9DBB");

interface DuelRound { question: string; answer: string; secs: number; late: boolean; score: number | null; verdict: string | null; presence?: number | null }

/** Détail du duel d'un élève : question, réplique et avis de l'IA sur le lien avec sa copie. */
function DuelDetail({ rounds }: { rounds: DuelRound[] }) {
  return (
    <div className="col" style={{ gap: 12, padding: "4px 0 8px" }}>
      {rounds.map((r, i) => (
        <div key={i} className="duel-round">
          <div className="small">{i === 0 ? "Le défi" : "La contre-attaque"} · {r.secs} s{r.late ? " (hors temps)" : ""}{r.presence != null ? ` · téléphone en main ${r.presence} %` : ""}</div>
          <div style={{ fontWeight: 700 }}>{r.question}</div>
          <blockquote>{r.answer}</blockquote>
          {r.score === null ? (
            <div className="muted">Pas d'avis de l'IA pour cette réplique (note calculée sans IA).</div>
          ) : (
            <div className="row" style={{ alignItems: "flex-start", gap: 10 }}>
              <span className="verdict" style={{ background: r.score >= 75 ? "#CFE0FF" : r.score >= 50 ? "#FFD23F" : "#FF9DBB" }}>{r.score} / 100</span>
              <span className="muted">{r.verdict}</span>
            </div>
          )}
        </div>
      ))}
    </div>
  );
}

export default function Suivi() {
  const { id } = useParams();
  const [d, setD] = useState<any>(null);
  const [devoirs, setDevoirs] = useState<Assignment[]>([]);
  const [error, setError] = useState("");
  const [open, setOpen] = useState<string | null>(null);

  useEffect(() => {
    api(`/assignments/${id}/tracking`).then(setD).catch((e) => setError(e.message));
  }, [id]);
  useEffect(() => { api<Assignment[]>("/assignments").then(setDevoirs).catch((e) => setError(e.message)); }, []);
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
        <div className="stat"><b>{s.hunts_done}</b>parties « Qui a écrit ça ? » terminées</div>
        <div className="stat"><b>{s.avg_confidence === null ? "—" : s.avg_confidence + " %"}</b>confiance moyenne ({s.evaluated} élève{s.evaluated > 1 ? "s" : ""} évalué{s.evaluated > 1 ? "s" : ""})</div>
      </div>
      <div className="card" style={{ overflowX: "auto", borderRadius: 22, padding: "8px 20px" }}>
        <table>
          <thead>
            <tr>
              <th>Élève</th><th>Copie</th><th>Répliques</th><th>Phrases reconnues</th>
              <th>Confiance<div style={{ fontSize: 12, fontWeight: 400 }}>probabilité de connaître le devoir</div></th>
              <th>À regarder</th>
            </tr>
          </thead>
          <tbody>
            {d.students.map((e: any) => (
              <Fragment key={e.email}>
              <tr>
                <td style={{ fontWeight: 700 }}>{e.name}{e.left && <div className="muted" style={{ fontWeight: 400 }}>a quitté la classe</div>}</td><td>{e.copy}</td><td>{e.replies}</td><td>{e.recognized}</td>
                <td>
                  <div className="col" style={{ gap: 6, minWidth: 150 }}>
                    <div className="row" style={{ alignItems: "baseline" }}>
                      <span style={{ fontFamily: "Bricolage Grotesque", fontWeight: 800, fontSize: 18 }}>{e.confidence === null ? "—" : e.confidence + " %"}</span>
                      <span style={{ fontSize: 13 }}>{niveau(e.confidence)}</span>
                    </div>
                    <div className="bar" style={{ height: 8 }}><span style={{ width: `${e.confidence ?? 0}%`, background: couleur(e.confidence) }} /></div>
                  </div>
                </td>
                <td>
                  {e.note}
                  {e.duel?.length > 0 && (
                    <button className="link" style={{ display: "block", padding: 0 }} aria-expanded={open === e.email} onClick={() => setOpen(open === e.email ? null : e.email)}>
                      {open === e.email ? "Masquer le duel" : "Voir le duel"}
                    </button>
                  )}
                </td>
              </tr>
              {open === e.email && (
                <tr><td colSpan={6}><DuelDetail rounds={e.duel} /></td></tr>
              )}
              </Fragment>
            ))}
          </tbody>
        </table>
      </div>
      <div className="muted" style={{ maxWidth: 900 }}>
        Confiance : probabilité estimée que l'élève connaisse son devoir, d'après ses répliques (notées par l'IA selon ce qu'elles retrouvent de la copie), les phrases reconnues, son temps de réponse et les capteurs du téléphone (tenu en main, levé face à l'élève, appli pas quittée). Les capteurs sont analysés sur le téléphone : seul un pourcentage est envoyé, jamais d'image ni de mesure brute. Elle reste vide tant que l'élève n'a pas assez joué.
      </div>
      <div className="muted">Les signaux aident à choisir avec qui discuter ; ils ne prouvent pas une triche.</div>
    </div>
  );
}
