import { useEffect, useRef, useState } from "react";
import { Link, useParams } from "react-router-dom";
import { api, post } from "../api";
import { askMotion, usePresence } from "../presence";
import { Back, Loading, Phone, Ripo } from "../ui";

type Phase = "load" | "wait" | "play" | "done";

const Recognition: any = (window as any).SpeechRecognition ?? (window as any).webkitSpeechRecognition;

export default function Duel() {
  const { id } = useParams();
  const [phase, setPhase] = useState<Phase>("load");
  const [mode, setMode] = useState<"ecrit" | "oral">("ecrit");
  const [allowed, setAllowed] = useState("Au choix");
  const [round, setRound] = useState(1);
  const [question, setQuestion] = useState("");
  const [total, setTotal] = useState(60);
  const [left, setLeft] = useState(60);
  const [text, setText] = useState("");
  const [listening, setListening] = useState(false);
  const [message, setMessage] = useState("");
  const [info, setInfo] = useState({ kind: "", title: "" });
  const [gained, setGained] = useState(0);
  const [error, setError] = useState("");
  const rec = useRef<any>(null);
  const presence = usePresence(phase === "play");

  const init = async () => {
    try {
      const st = await api(`/assignments/${id}/status`);
      setAllowed(st.assignment.answer_mode);
      setInfo({ kind: st.assignment.kind, title: st.assignment.title });
      if (st.assignment.answer_mode === "À l’oral") setMode("oral");
      setPhase(st.duel_rounds_done >= 2 ? "done" : "wait");
      setRound(st.duel_rounds_done + 1);
      setGained(st.duel_rounds_done * 50);
    } catch (e) {
      setError((e as Error).message);
    }
  };
  useEffect(() => { init(); }, [id]);

  useEffect(() => {
    if (phase !== "play") return;
    const t = setInterval(() => setLeft((l) => Math.max(0, l - 1)), 1000);
    return () => clearInterval(t);
  }, [phase]);

  const start = async () => {
    setError("");
    askMotion();
    try {
      const r = await post(`/assignments/${id}/duel/start`);
      if (r.done) return setPhase("done");
      setRound(r.round);
      setQuestion(r.question);
      setTotal(r.seconds);
      setLeft(r.remaining);
      setText("");
      setMessage(r.restarted ? "Tu avais quitté la manche : voici une nouvelle question." : "");
      setPhase("play");
    } catch (e) {
      setError((e as Error).message);
    }
  };

  const toggleMic = () => {
    if (!Recognition) return setMessage("La dictée n’est pas disponible sur ce navigateur : écris ta réplique.");
    if (listening) { rec.current?.stop(); return; }
    const r = new Recognition();
    r.lang = "fr-FR";
    r.continuous = true;
    r.interimResults = false;
    r.onresult = (ev: any) => setText((t) => (t + " " + Array.from(ev.results).slice(ev.resultIndex).map((x: any) => x[0].transcript).join(" ")).trim());
    r.onend = () => setListening(false);
    r.onerror = () => setListening(false);
    rec.current = r;
    r.start();
    setListening(true);
    setMessage("");
  };

  const send = async () => {
    if (!text.trim()) return setMessage(mode === "ecrit" ? "Écris ta réplique avant d’envoyer." : "Enregistre ta réplique avant d’envoyer.");
    rec.current?.stop();
    try {
      const r = await post(`/assignments/${id}/duel/answer`, { answer: text, presence: presence.report() });
      setGained((g) => g + r.gained);
      if (r.done) setPhase("done"); else { setRound(round + 1); setPhase("wait"); }
    } catch (e) {
      setMessage((e as Error).message);
    }
  };

  if (phase === "load") return error ? <Phone><Back to={`/eleve/devoir/${id}/jeux`} /><div className="err">{error}</div></Phone> : <Loading />;
  const shown = phase === "play" ? left : total;
  const mm = Math.floor(shown / 60), ss = String(shown % 60).padStart(2, "0");

  return (
    <Phone page="stage wide">
      <div className="row between">
        <Back to={`/eleve/devoir/${id}/jeux`} />
        <div style={{ fontWeight: 700, fontSize: 15 }}>{phase === "done" ? "Défi terminé" : `Manche ${round} sur 2`}</div>
        <div className="timer" aria-live="off">{`${mm}:${ss}`}</div>
      </div>
      <div className="bar" style={{ height: 10 }}><span style={{ width: phase === "play" ? `${(left / total) * 100}%` : "100%" }} /></div>

      {phase === "wait" && (
        <div className="col center grow stage-in" style={{ justifyContent: "center", gap: 18 }}>
          <div className="card" style={{ alignSelf: "center", borderRadius: 16, padding: "10px 16px", gap: 2 }}>
            <div className="small">Ton devoir · {info.kind}</div>
            <div style={{ fontWeight: 700, fontSize: 16, lineHeight: 1.3 }}>{info.title}</div>
          </div>
          <Ripo mood="duel" size={116} />
          <h1 style={{ fontSize: 36, lineHeight: 1.1 }}>{round === 1 ? "Prêt pour le duel ?" : "+ 50 XP ! La contre-attaque arrive"}</h1>
          <p style={{ margin: 0, fontSize: 17, lineHeight: 1.5 }}>La question apparaît au départ du chrono. Réponds avec tes mots, ton téléphone en main.</p>
          <div className="pill" style={{ alignSelf: "center" }}>+ 50 XP à gagner</div>
          <div className="err">{error}</div>
          <button className="btn yellow" style={{ alignSelf: "stretch" }} onClick={start}>Lancer la manche</button>
        </div>
      )}

      {phase === "play" && (
        <div className="col grow duelplay" style={{ gap: 14 }}>
          {presence.warning && <div className="presence-warn" role="status">{presence.warning}</div>}
          <div className="card violet" style={{ borderRadius: 22, padding: 20 }}>
            <div className="small">{round === 1 ? "Le défi, sur ta copie" : "La contre-attaque"}</div>
            <h1 style={{ fontSize: 22, lineHeight: 1.25 }}>{question}</h1>
          </div>
          {allowed === "Au choix" && (
            <div className="tabs" style={{ marginTop: 6 }}>
              <button className={mode === "ecrit" ? "on" : ""} aria-pressed={mode === "ecrit"} onClick={() => setMode("ecrit")}>À l'écrit</button>
              <button className={mode === "oral" ? "on" : ""} aria-pressed={mode === "oral"} onClick={() => setMode("oral")}>À l'oral</button>
            </div>
          )}
          {mode === "ecrit" ? (
            <div className="col grow" style={{ gap: 8 }}>
              <label htmlFor="replique" style={{ fontWeight: 700, fontSize: 15 }}>Ta réplique</label>
              <textarea id="replique" value={text} onChange={(e) => { setText(e.target.value); setMessage(""); }} placeholder="Écris avec tes mots." style={{ flex: 1, minHeight: 120, resize: "none", padding: 14, border: "2px solid var(--ink)", borderRadius: 16, fontSize: 16, lineHeight: 1.45 }} />
            </div>
          ) : (
            <div className="col center grow card" style={{ justifyContent: "center", gap: 14, borderRadius: 16 }}>
              <button onClick={toggleMic} aria-label={listening ? "Arrêter l'enregistrement" : "Commencer à parler"} style={{ width: 96, height: 96, borderRadius: "50%", border: "2px solid var(--ink)", boxShadow: "0 5px 0 var(--ink)", cursor: "pointer", display: "flex", alignItems: "center", justifyContent: "center", background: listening ? "var(--pink)" : "var(--yellow)" }}>
                <svg aria-hidden="true" width="40" height="40" viewBox="0 0 24 24" fill="none" stroke="#17132E" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round"><rect x="9" y="3" width="6" height="12" rx="3" /><path d="M5 11a7 7 0 0 0 14 0M12 18v3" /></svg>
              </button>
              <div style={{ fontSize: 15, fontWeight: 500 }}>{listening ? "Je t’écoute… touche pour arrêter" : text ? "Réponse enregistrée. Tu peux l’envoyer." : "Touche le micro et explique à voix haute"}</div>
              {text && <div className="muted" style={{ maxHeight: 90, overflow: "auto" }}>« {text} »</div>}
            </div>
          )}
          <div className="err" aria-live="polite">{message || (left === 0 ? "Temps écoulé, envoie ce que tu as." : "")}</div>
          <button className="btn yellow" onClick={send}>Envoyer ma réplique</button>
        </div>
      )}

      {phase === "done" && (
        <div className="col center grow stage-in" style={{ justifyContent: "center", gap: 18 }}>
          <Ripo mood="win" size={130} />
          <h1 style={{ fontSize: 36, lineHeight: 1.1 }}>Duel remporté !</h1>
          <p style={{ margin: 0, fontSize: 17, lineHeight: 1.5 }}>Tu as tenu les deux manches : + 100 XP et le badge Duelliste.</p>
          <Link className="btn yellow" style={{ alignSelf: "stretch" }} to={`/eleve/devoir/${id}/chasse`}>Enchaîner avec « Qui a écrit ça ? »</Link>
          <Link className="btn ghost" style={{ alignSelf: "stretch" }} to={`/eleve/devoir/${id}/jeux`}>Plus tard : salle de jeux</Link>
        </div>
      )}
    </Phone>
  );
}
