import { useEffect, useState } from "react";
import { Link, useParams } from "react-router-dom";
import { api } from "../api";
import { Back, Loading, Phone, Ripo } from "../ui";

export default function Coffre() {
  const { id } = useParams();
  const [r, setR] = useState<any>(null);
  const [open, setOpen] = useState(false);
  const [error, setError] = useState("");

  useEffect(() => { api(`/assignments/${id}/reward`).then(setR).catch((e) => setError(e.message)); }, [id]);
  if (error) return <Phone page="stage"><Back to={`/eleve/devoir/${id}/jeux`} /><div className="err">{error}</div></Phone>;
  if (!r) return <Loading />;

  if (!r.ready) {
    return (
      <Phone page="stage">
        <Back to={`/eleve/devoir/${id}/jeux`} />
        <h1 style={{ fontSize: 30 }}>Ton coffre est encore fermé</h1>
        <p className="muted">Termine les deux jeux pour l’ouvrir.</p>
        <Link className="btn yellow" to={`/eleve/devoir/${id}/jeux`}>Retour à la salle de jeux</Link>
      </Phone>
    );
  }

  return (
    <Phone tone="violet" page="stage">
      {!open ? (
        <div className="col center grow" style={{ justifyContent: "center", gap: 22 }}>
          <h1 style={{ fontSize: 34, fontWeight: 800 }}>Ton coffre est prêt !</h1>
          <svg aria-hidden="true" width="190" height="160" viewBox="0 0 190 160"><path d="M15 70 Q15 18 95 18 Q175 18 175 70 Z" fill="#FFD23F" stroke="#17132E" strokeWidth="6" /><rect x="15" y="70" width="160" height="76" rx="8" fill="#FFB02E" stroke="#17132E" strokeWidth="6" /><rect x="80" y="56" width="30" height="40" rx="6" fill="#FFFFFF" stroke="#17132E" strokeWidth="6" /></svg>
          <button className="btn yellow" style={{ alignSelf: "stretch" }} onClick={() => setOpen(true)}>Ouvrir le coffre</button>
        </div>
      ) : (
        <div className="col center grow" style={{ justifyContent: "center", gap: 16 }}>
          <div style={{ width: 130, height: 130, borderRadius: "50%", background: "var(--blue)", border: "2px solid var(--ink)", display: "flex", alignItems: "center", justifyContent: "center" }}><Ripo mood="win" size={112} /></div>
          <h1 style={{ fontSize: 40, fontWeight: 800 }}>+ {r.total} XP</h1>
          <div style={{ fontWeight: 700, fontSize: 20 }}>Niveau {r.user.level}</div>
          <div className="card" style={{ alignSelf: "stretch", textAlign: "left", gap: 10, fontSize: 15 }}>
            <div className="row between"><span>Duel : 2 manches</span><b>+ {r.duel_xp} XP</b></div>
            <div className="row between"><span>Chasse : 3 erreurs</span><b>+ {r.hunt_xp} XP</b></div>
            <div className="row between"><span>Bonus sans faute</span><b>+ {r.bonus} XP</b></div>
          </div>
          {r.user.badges.length > 0 && (
            <div className="badge" style={{ alignSelf: "stretch", textAlign: "left" }}>
              <div className="small">Mes badges</div>
              <div style={{ fontFamily: "Bricolage Grotesque", fontWeight: 800, fontSize: 24 }}>{r.user.badges.join(" · ")}</div>
            </div>
          )}
          <Link className="btn yellow" style={{ alignSelf: "stretch" }} to="/eleve/recompenses">Voir mes récompenses</Link>
          <Link className="btn" style={{ alignSelf: "stretch" }} to="/eleve">Retour à mes devoirs</Link>
        </div>
      )}
    </Phone>
  );
}
