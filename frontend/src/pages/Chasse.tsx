import { useEffect, useState } from "react";
import { Link, useParams } from "react-router-dom";
import { api, post } from "../api";
import { Back, Heart, Loading, Phone, Ripo } from "../ui";

interface HuntState {
  id: string;
  words: { text: string; fixed: boolean }[];
  lives: number;
  found: number;
  total: number;
  finished: boolean;
  won: boolean;
  xp: number;
}

export default function Chasse() {
  const { id } = useParams();
  const [h, setH] = useState<HuntState | null>(null);
  const [choice, setChoice] = useState<{ index: number; word: string; options: string[] } | null>(null);
  const [feedback, setFeedback] = useState("");
  const [error, setError] = useState("");
  const [devoir, setDevoir] = useState("");

  const load = async () => {
    setError("");
    try {
      setH(await post(`/assignments/${id}/hunt/start`));
      setChoice(null);
      setFeedback("");
    } catch (e) {
      setError((e as Error).message);
    }
  };
  useEffect(() => { load(); }, [id]);
  useEffect(() => {
    api(`/assignments/${id}/status`).then((st) => setDevoir(`${st.assignment.kind} : ${st.assignment.title}`)).catch(() => {});
  }, [id]);

  if (!h) return error ? <Phone><Back to={`/eleve/devoir/${id}/jeux`} /><div className="err">{error}</div></Phone> : <Loading />;
  const live = !h.finished;

  const tap = async (index: number) => {
    if (!live || h.words[index].fixed) return;
    try {
      const r = await post(`/hunts/${h.id}/tap`, { index });
      setH(r.hunt);
      if (r.fault) { setChoice({ index, word: r.word, options: r.options }); setFeedback(""); }
      else { setChoice(null); setFeedback(r.message); }
    } catch (e) { setFeedback((e as Error).message); }
  };

  const fix = async (opt: string) => {
    if (!choice) return;
    try {
      const r = await post(`/hunts/${h.id}/fix`, { index: choice.index, choice: opt });
      setH(r.hunt);
      setFeedback(r.message);
      if (r.correct) setChoice(null);
    } catch (e) { setFeedback((e as Error).message); }
  };

  const hint = async () => {
    try {
      const r = await post(`/hunts/${h.id}/hint`);
      setH(r.hunt);
      setChoice(null);
      setFeedback(r.message);
    } catch (e) { setFeedback((e as Error).message); }
  };

  return (
    <Phone page="duo mainfirst">
      <div className="row between pg-head">
        <Back to={`/eleve/devoir/${id}/jeux`} />
        <div className="row" style={{ gap: 4 }} role="img" aria-label={`${h.lives} cœurs restants`}>
          {[0, 1, 2].map((i) => <Heart key={i} full={i < h.lives} />)}
        </div>
        <div className="chip" aria-live="polite">{h.found}/{h.total} · {h.xp} XP</div>
      </div>
      <section className="pg-main">
      <h1 style={{ fontSize: 32, lineHeight: 1.1, fontWeight: 800 }}>Chasse à l'erreur</h1>
      {devoir && <div className="small" style={{ lineHeight: 1.35 }}>Ton devoir · {devoir}</div>}
      <p style={{ margin: 0, fontSize: 15, lineHeight: 1.45 }}>Touche les 3 mots fautifs. Une erreur de ta part ou un indice coûte un cœur.</p>

      <div className="words" role="group" aria-label="Extrait de ta copie">
        {h.words.map((w, i) => (
          <button key={i} className={`word ${w.fixed ? "fixed" : choice?.index === i ? "sel" : ""}`} onClick={() => tap(i)}>{w.text}</button>
        ))}
      </div>
      </section>

      <aside className="pg-side col pg-bottom" aria-live="polite">
        {choice && live && (
          <>
            <div style={{ fontWeight: 700, fontSize: 16 }}>Comment corriger « {choice.word} » ?</div>
            <div className="opts">
              {choice.options.map((o) => <button key={o} className="btn" onClick={() => fix(o)}>{o}</button>)}
            </div>
          </>
        )}
        <div className="row" style={{ gap: 10, minHeight: 64 }}>
          <Ripo mood={h.won ? "win" : h.finished ? "oops" : "think"} size={64} />
          <div style={{ flex: 1, fontSize: 15, lineHeight: 1.45, fontWeight: 500 }}>
            {h.finished && !h.won ? "Plus de cœurs ! Ton extrait change si tu rejoues." : feedback || "À toi de jouer !"}
          </div>
        </div>
        {live && <button className="btn ghost" onClick={hint}>Un indice ?</button>}
        {h.won && (
          <>
            <Link className="btn yellow" to={`/eleve/devoir/${id}/coffre`}>Ouvrir mon coffre</Link>
            <Link className="btn ghost" to={`/eleve/devoir/${id}/jeux`}>Retour à la salle de jeux</Link>
          </>
        )}
        {h.finished && !h.won && <button className="btn yellow" onClick={load}>Rejouer la chasse</button>}
      </aside>
    </Phone>
  );
}
