import { useEffect, useState } from "react";
import { Link } from "react-router-dom";
import { api, formatDate, post, type ClassInfo } from "../api";
import { useAuth } from "../auth";
import { Loading, TeacherBar } from "../ui";

const FAUTES = "Il doit reconnaître ses propres phrases parmi des imitations.";
const TYPES: Record<string, { titre: string; defi: string; chasse: string }> = {
  "Dissertation": { titre: "Les réseaux sociaux rapprochent-ils les gens ?", defi: "Il justifie ses arguments et ses exemples.", chasse: FAUTES },
  "Commentaire de texte": { titre: "Commenter l’extrait distribué en classe", defi: "Il défend son interprétation avec des citations.", chasse: FAUTES },
  "Rédaction": { titre: "Raconte un souvenir qui t’a marqué", defi: "Il explique ses choix de récit et de vocabulaire.", chasse: FAUTES },
  "Grammaire et conjugaison": { titre: "Accorder le verbe avec son sujet", defi: "Il explique la règle utilisée pour chaque réponse.", chasse: "Il doit reconnaître ses propres phrases parmi des imitations." },
  "Questions de lecture": { titre: "Questions sur le chapitre lu", defi: "Il justifie ses réponses avec des passages du livre.", chasse: "Il doit reconnaître ses propres phrases parmi des imitations." },
  "Autre…": { titre: "", defi: "Il explique les choix faits dans sa copie.", chasse: "Il doit reconnaître ses propres phrases parmi des imitations." },
};
const MODES = ["À l’écrit", "À l’oral", "Au choix"];

export default function ProfDevoir() {
  const { user } = useAuth();
  const [classes, setClasses] = useState<ClassInfo[] | null>(null);
  const [type, setType] = useState("Dissertation");
  const [typeLibre, setTypeLibre] = useState("");
  const [titreSaisi, setTitreSaisi] = useState<string | null>(null);
  const [consigne, setConsigne] = useState("Rédige une introduction, deux parties avec des exemples et une conclusion.");
  const [classe, setClasse] = useState("");
  const [date, setDate] = useState(() => new Date(Date.now() + 7 * 864e5).toISOString().slice(0, 10));
  const [defi, setDefi] = useState(true);
  const [chasse, setChasse] = useState(true);
  const [mode, setMode] = useState("Au choix");
  const [message, setMessage] = useState("");
  const [done, setDone] = useState("");
  const [error, setError] = useState("");

  useEffect(() => { api<ClassInfo[]>("/classes").then((c) => { setClasses(c); if (c[0]) setClasse(c[0].id); }).catch((e) => setError(e.message)); }, []);
  if (error && user) return <div className="desk"><TeacherBar current="devoir" /><div className="err">{error}</div><Link to="/prof">Retour</Link></div>;
  if (!classes || !user) return <Loading />;

  const d = TYPES[type];
  const titre = titreSaisi ?? d.titre;
  const nomType = type === "Autre…" ? typeLibre || "Exercice" : type;
  const maj = (f: () => void) => { f(); setDone(""); setMessage(""); };

  const envoyer = async () => {
    if (!classe) return setMessage("Créez d’abord une classe.");
    if (!titre.trim()) return setMessage("Écrivez un sujet avant d’envoyer.");
    if (!defi && !chasse) return setMessage("Choisissez au moins un jeu.");
    try {
      await post("/assignments", { class_id: classe, kind: nomType, title: titre, instructions: consigne, due: date, duel: defi, hunt: chasse, answer_mode: mode });
      setDone(`Devoir envoyé à la classe de ${classes.find((c) => c.id === classe)?.name}.`);
    } catch (e) { setMessage((e as Error).message); }
  };

  return (
    <div className="desk">
      <TeacherBar current="devoir" />
      <h1 style={{ fontSize: 36, fontWeight: 800 }}>Donner un devoir</h1>
      <div className="split">
        <div className="main card big">
          <div className="col" style={{ gap: 8 }}>
            <div style={{ fontWeight: 700 }}>Type d'exercice</div>
            <div className="row wrap">
              {Object.keys(TYPES).map((t) => <button key={t} className={`toggle plain ${type === t ? "on" : ""}`} aria-pressed={type === t} onClick={() => maj(() => { setType(t); setTitreSaisi(null); setConsigne(""); })}>{t}</button>)}
            </div>
            {type === "Autre…" && <input className="text" aria-label="Type d'exercice" value={typeLibre} onChange={(e) => setTypeLibre(e.target.value)} placeholder="Décrivez le type d'exercice" />}
          </div>
          <label className="field">Sujet ou titre
            <input value={titre} onChange={(e) => maj(() => setTitreSaisi(e.target.value))} placeholder="Écrivez votre sujet" />
          </label>
          <label className="field">Consignes
            <textarea value={consigne} onChange={(e) => maj(() => setConsigne(e.target.value))} style={{ height: 90 }} placeholder="Longueur attendue, documents à utiliser, questions…" />
          </label>
          <div className="row wrap" style={{ gap: 16, alignItems: "flex-start" }}>
            <label className="field" style={{ flex: "1 1 200px" }}>Classe
              <select value={classe} onChange={(e) => maj(() => setClasse(e.target.value))}>
                {classes.map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}
              </select>
            </label>
            <label className="field" style={{ flex: "1 1 200px" }}>À rendre le
              <input type="date" value={date} onChange={(e) => maj(() => setDate(e.target.value))} />
            </label>
          </div>
          <div className="col" style={{ gap: 8 }}>
            <div style={{ fontWeight: 700 }}>Jeux après la photo</div>
            <div className="row wrap">
              <button className={`toggle ${defi ? "on" : ""}`} aria-pressed={defi} onClick={() => maj(() => setDefi(!defi))}>{defi ? "✓ " : "+ "}Défi puis réplique</button>
              <button className={`toggle ${chasse ? "on" : ""}`} aria-pressed={chasse} onClick={() => maj(() => setChasse(!chasse))}>{chasse ? "✓ " : "+ "}Qui a écrit ça ?</button>
            </div>
          </div>
          {defi && (
            <div className="col" style={{ gap: 8 }}>
              <div style={{ fontWeight: 700 }}>Réponse de l'élève au défi</div>
              <div className="row wrap">
                {MODES.map((m) => <button key={m} className={`toggle plain ${mode === m ? "on" : ""}`} aria-pressed={mode === m} onClick={() => maj(() => setMode(m))}>{m}</button>)}
              </div>
            </div>
          )}
        </div>
        <div className="side">
          <div style={{ fontWeight: 700 }}>Ce que l'élève recevra</div>
          <div className="card violet" style={{ padding: 20 }}>
            <div className="small">{user.subject} · {nomType}</div>
            <div style={{ fontFamily: "Bricolage Grotesque", fontWeight: 700, fontSize: 23, lineHeight: 1.2, overflowWrap: "anywhere" }}>{titre || "Votre sujet apparaîtra ici"}</div>
            <div className="muted" style={{ whiteSpace: "pre-wrap", overflowWrap: "anywhere" }}>{consigne}</div>
            <div className="small">{date ? `À rendre ${formatDate(date)}` : "Date à choisir"}</div>
          </div>
          {defi && <div className="preview-box"><b>Défi puis réplique</b>{d.defi} Réponse : {mode.toLowerCase()}.</div>}
          {chasse && <div className="preview-box"><b>Qui a écrit ça ?</b>{d.chasse}</div>}
          <div className="err" aria-live="polite">{message}</div>
          {!done ? (
            <button className="btn yellow" onClick={envoyer}>Donner le devoir</button>
          ) : (
            <div className="card blue">
              <b>{done}</b>
              <Link to="/prof" className="link-line">Retour à mes classes</Link>
            </div>
          )}
        </div>
      </div>
    </div>
  );
}
