import { useEffect, useState } from "react";
import { Link, useParams } from "react-router-dom";
import { api, formatDate } from "../api";
import { useAuth } from "../auth";
import { Back, Loading, Phone, Ripo, XpCard } from "../ui";

export default function Jeux() {
  const { id } = useParams();
  const { user } = useAuth();
  const [st, setSt] = useState<any>(null);
  const [error, setError] = useState("");

  useEffect(() => { api(`/assignments/${id}/status`).then(setSt).catch((e) => setError(e.message)); }, [id]);
  if (error) return <Phone><Back to="/eleve" /><div className="err">{error}</div></Phone>;
  if (!st || !user) return <Loading />;
  const a = st.assignment;
  if (!st.pages) {
    return (
      <Phone>
        <Back to="/eleve" />
        <h1>Envoie d’abord ta copie</h1>
        <Link className="btn yellow" to={`/eleve/devoir/${id}/photos`}>Photographier ma copie</Link>
      </Phone>
    );
  }
  const allDone = (!a.duel || st.duel_rounds_done >= 2) && (!a.hunt || st.hunt_finished);

  return (
    <Phone page="duo">
      <div className="row pg-head">
        <Back to="/eleve" />
        <h1 style={{ fontSize: 28 }}>Salle de jeux</h1>
        <span style={{ marginLeft: "auto" }}><Ripo mood="duel" size={64} /></span>
      </div>
      <aside className="pg-side">
      <div className="card" style={{ borderRadius: 18, padding: "12px 16px" }}>
        <div className="small">Ton devoir · {a.kind} · {formatDate(a.due)}</div>
        <div style={{ fontWeight: 700, fontSize: 17, lineHeight: 1.25 }}>{a.title}</div>
        <div className="muted">Choisis ton jeu et joue quand tu veux, dans l’ordre que tu veux.</div>
      </div>
      <XpCard level={user.level} inLevel={user.xp_in_level} per={user.xp_per_level} />
      </aside>
      <section className="pg-main">
      <div className="cards">
      {a.duel && (
        <div className="card violet">
          <h2 style={{ fontSize: 22, fontWeight: 800 }}>Le duel : défi puis réplique</h2>
          <div className="muted">Deux manches chronométrées sur ta copie. Les questions restent cachées jusqu’au départ.</div>
          <div className="pill">Jusqu’à 100 XP · badge Duelliste</div>
          <Link className="btn" to={`/eleve/devoir/${id}/duel`}>{st.duel_rounds_done >= 2 ? "Duel terminé" : st.duel_rounds_done === 1 ? "Reprendre le duel" : "Entrer dans le duel"}</Link>
        </div>
      )}
      {a.hunt && (
        <div className="card pink">
          <h2 style={{ fontSize: 22, fontWeight: 800 }}>Qui a écrit ça ?</h2>
          <div className="muted">Une phrase de ta copie, ou une imitation ? 10 secondes pour trancher.</div>
          <div className="pill">Jusqu’à 100 XP · badge Œil de lynx</div>
          <Link className="btn" to={`/eleve/devoir/${id}/chasse`}>{st.hunt_finished ? "Partie terminée" : "Jouer"}</Link>
        </div>
      )}
      </div>
      <Link to={`/eleve/devoir/${id}/coffre`} className="btn yellow pg-bottom" style={{ opacity: allDone ? 1 : 0.7 }}>
        Mon coffre {allDone ? "" : "(après les 2 jeux)"}
      </Link>
      </section>
    </Phone>
  );
}
