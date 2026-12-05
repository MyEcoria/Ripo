import { useEffect } from "react";
import { useAuth } from "../auth";
import { Back, Loading, Phone, Ripo } from "../ui";

const CATALOGUE = [
  { nom: "Duelliste", how: "Tiens les deux manches d’un duel." },
  { nom: "Œil de lynx", how: "Trouve les 3 erreurs d’une chasse." },
];

export default function Recompenses() {
  const { user, refresh } = useAuth();
  useEffect(() => { refresh(); }, []);
  if (!user) return <Loading />;
  return (
    <Phone page="stage wide">
      <div className="row"><Back to="/eleve" /><h1 style={{ fontSize: 28 }}>Mes récompenses</h1></div>
      <div className="row" style={{ gap: 14 }}>
        <Ripo size={76} />
        <div className="bubble">Niveau {user.level} · {user.xp} XP au total. Série de {user.streak} jour{user.streak > 1 ? "s" : ""} !</div>
      </div>
      <div className="card" style={{ gap: 8 }}>
        <span className="row between" style={{ fontWeight: 700 }}><span>Niveau {user.level}</span><span>{user.xp_in_level} / {user.xp_per_level} XP</span></span>
        <span className="bar"><span style={{ width: `${(user.xp_in_level / user.xp_per_level) * 100}%` }} /></span>
      </div>
      <h2 style={{ fontSize: 22 }}>Badges</h2>
      <div className="cards">
      {CATALOGUE.map((b) => {
        const has = user.badges.includes(b.nom);
        return (
          <div key={b.nom} className={`badge ${has ? "" : "locked"}`}>
            <div className="small">{has ? "Obtenu" : "À débloquer"}</div>
            <div style={{ fontFamily: "Bricolage Grotesque", fontWeight: 800, fontSize: 22 }}>{b.nom}</div>
            <div className="muted">{b.how}</div>
          </div>
        );
      })}
      </div>
    </Phone>
  );
}
