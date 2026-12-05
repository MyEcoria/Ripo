import { useEffect, useRef, useState } from "react";
import { Link, useParams } from "react-router-dom";
import { api, post } from "../api";
import { askMotion, usePresence } from "../presence";
import { Back, Loading, Phone, Ripo } from "../ui";

interface State {
  id: string;
  total: number;
  answered: number;
  score: number;
  finished: boolean;
  won: boolean;
  xp: number;
}
interface Round { index: number; total: number; sentence: string; seconds: number }
interface Result { correct: boolean; late: boolean; was_original: boolean; original: string; state: State }
type Phase = "load" | "intro" | "play" | "feedback" | "end";

const SECONDS = 10;

export default function Chasse() {
  const { id } = useParams();
  const [phase, setPhase] = useState<Phase>("load");
  const [state, setState] = useState<State | null>(null);
  const [round, setRound] = useState<Round | null>(null);
  const [result, setResult] = useState<Result | null>(null);
  const [left, setLeft] = useState(SECONDS);
  const [sending, setSending] = useState(false);
  const [error, setError] = useState("");
  const [duelDone, setDuelDone] = useState(false);
  const deadline = useRef(0);
  const sent = useRef(false);
  const presence = usePresence(phase === "play");

  const finish = (s: State) => { setState(s); setPhase("end"); };

  const nextRound = async (huntId: string) => {
    setError("");
    try {
      const r: Round = await post(`/hunts/${huntId}/next`);
      deadline.current = Date.now() + r.seconds * 1000;
      sent.current = false;
      setRound(r);
      setLeft(r.seconds);
      setSending(false);
      setPhase("play");
    } catch (e) {
      setError((e as Error).message);
    }
  };

  useEffect(() => {
    (async () => {
      try {
        const s: State = await post(`/assignments/${id}/hunt/start`);
        setState(s);
        if (s.finished) setPhase("end");
        else if (s.answered > 0) await nextRound(s.id);
        else setPhase("intro");
      } catch (e) {
        setError((e as Error).message);
      }
    })();
    api(`/assignments/${id}/status`)
      .then((st) => setDuelDone(!st.assignment.duel || st.duel_rounds_done >= 2))
      .catch(() => {});
  }, [id]);

  const answer = async (mine: boolean | null) => {
    if (!state || sent.current) return;
    sent.current = true;
    setSending(true);
    try {
      const r: Result = await post(`/hunts/${state.id}/answer`, { mine, presence: presence.report() });
      setResult(r);
      setState(r.state);
      setPhase("feedback");
    } catch (e) {
      sent.current = false;
      setError((e as Error).message);
    }
    setSending(false);
  };

  useEffect(() => {
    if (phase !== "play") return;
    const t = setInterval(() => {
      const secs = Math.max(0, Math.ceil((deadline.current - Date.now()) / 1000));
      setLeft(secs);
      if (secs === 0) answer(null);
    }, 250);
    return () => clearInterval(t);
  }, [phase, state?.id]);

  const back = <Back to={`/eleve/devoir/${id}/jeux`} />;
  if (phase === "load") return error ? <Phone>{back}<div className="err">{error}</div></Phone> : <Loading text="Ripo prépare tes phrases… (quelques secondes)" />;
  const title = <h1 style={{ fontSize: 32, lineHeight: 1.1, fontWeight: 800 }}>Qui a écrit ça ?</h1>;

  if (phase === "intro" && state) {
    return (
      <Phone page="stage">
        {back}
        <div className="col center grow stage-in" style={{ justifyContent: "center", gap: 18 }}>
          {title}
          <Ripo mood="think" size={116} />
          <div className="card" style={{ borderRadius: 18, padding: "14px 18px", fontSize: 16, lineHeight: 1.5, fontWeight: 500 }}>
            Je te montre des phrases. Certaines viennent de ta copie, d'autres sont des imitations. Tu as 10 secondes pour dire si c'est la tienne. Garde ton téléphone en main.
          </div>
          <div className="pill">{state.total} phrases à juger</div>
          <div className="err" aria-live="polite">{error}</div>
          <button className="btn yellow" style={{ alignSelf: "stretch" }} onClick={() => { askMotion(); nextRound(state.id); }}>Commencer</button>
        </div>
      </Phone>
    );
  }

  if (phase === "play" && round) {
    return (
      <Phone page="stage">
        <div className="row between">
          {back}
          <div style={{ fontWeight: 700, fontSize: 15 }}>Phrase {round.index} sur {round.total}</div>
          <div className="timer" role="timer" aria-label={`${left} secondes restantes`}>{left} s</div>
        </div>
        <div className="bar" style={{ height: 10 }}><span style={{ width: `${(left / SECONDS) * 100}%` }} /></div>
        <div className="col grow stage-in" style={{ gap: 14, justifyContent: "center" }}>
          {presence.warning && <div className="presence-warn" role="status">{presence.warning}</div>}
          <div className="card violet" style={{ borderRadius: 22, padding: 22 }}>
            <div className="small">Est-ce ta phrase ?</div>
            <p style={{ margin: 0, fontFamily: "Bricolage Grotesque", fontWeight: 700, fontSize: 24, lineHeight: 1.3 }}>« {round.sentence} »</p>
          </div>
          <div className="err" aria-live="polite">{error}</div>
          <button className="btn yellow" disabled={sending} onClick={() => answer(true)}>C'est ma phrase</button>
          <button className="btn" disabled={sending} onClick={() => answer(false)}>Ce n'est pas la mienne</button>
        </div>
      </Phone>
    );
  }

  if (phase === "feedback" && result && state) {
    const last = state.finished;
    const verdict = result.late ? "Trop tard !" : result.correct ? "Bien vu !" : "Raté !";
    return (
      <Phone page="stage">
        <div className="row between">{back}<div className="chip">{state.score} / {state.total}</div></div>
        <div className="col center grow stage-in" style={{ justifyContent: "center", gap: 16 }} aria-live="polite">
          <Ripo mood={result.correct ? "win" : "oops"} size={116} />
          <h1 style={{ fontSize: 34, lineHeight: 1.1 }}>{verdict}</h1>
          <p style={{ margin: 0, fontSize: 16, lineHeight: 1.45 }}>
            {result.was_original ? "C'était bien ta phrase." : "Ce n'était pas ta phrase."}
          </p>
          {!result.was_original && (
            <div className="card" style={{ borderRadius: 16, padding: "12px 16px", fontSize: 16, lineHeight: 1.45 }}>
              Ta vraie phrase : « {result.original} »
            </div>
          )}
          <button className="btn yellow" style={{ alignSelf: "stretch" }} onClick={() => (last ? setPhase("end") : nextRound(state.id))}>
            {last ? "Voir mon score" : "Phrase suivante"}
          </button>
          <div className="err">{error}</div>
        </div>
      </Phone>
    );
  }

  if (!state) return <Loading />;
  return (
    <Phone page="stage">
      {back}
      <div className="col center grow stage-in" style={{ justifyContent: "center", gap: 18 }} aria-live="polite">
        <Ripo mood={state.won ? "win" : "happy"} size={130} />
        <h1 style={{ fontSize: 34, lineHeight: 1.1 }}>{state.score} / {state.total} phrases reconnues</h1>
        <p style={{ margin: 0, fontSize: 17, lineHeight: 1.5 }}>{state.won ? "Tu connais bien ta copie : badge Œil de lynx !" : "Ce sera pour une prochaine fois."}</p>
        <div className="pill">+ {state.xp} XP</div>
        {duelDone && <Link className="btn yellow" style={{ alignSelf: "stretch" }} to={`/eleve/devoir/${id}/coffre`}>Ouvrir mon coffre</Link>}
        <Link className={duelDone ? "btn ghost" : "btn yellow"} style={{ alignSelf: "stretch" }} to={`/eleve/devoir/${id}/jeux`}>Retour à la salle de jeux</Link>
      </div>
    </Phone>
  );
}
