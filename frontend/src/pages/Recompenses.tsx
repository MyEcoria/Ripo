import { useEffect } from "react";
import { useAuth } from "../auth";
import { Back, Loading, Phone, Ripo } from "../ui";

const CATALOGUE = [
  { nom: "Duelliste", how: "Tenir les 2 manches" },
  { nom: "Œil de lynx", how: "Reconnaître 2 phrases sur 3 à « Qui a écrit ça ? »" },
  { nom: "Régulier", how: "4 devoirs d’affilée" },
  { nom: "Orateur", how: "3 répliques à l’oral" },
  { nom: "Éclair", how: "Répliquer en moins de 30 s" },
  { nom: "Légende", how: "10 devoirs d’affilée" },
];

export default function Recompenses() {
  const { user, refresh } = useAuth();
  useEffect(() => { refresh(); }, []);
  if (!user) return <Loading />;
  const gained = CATALOGUE.filter((b) => user.badges.includes(b.nom)).length;
  const missing = user.xp_per_level - user.xp_in_level;
  return (
    <Phone page="stage wide">
      <div className="row"><Back to="/eleve" /><h1 style={{ fontSize: 28 }}>Mes récompenses</h1></div>
      <div className="card" style={{ gap: 8 }}>
        <span className="row between" style={{ fontWeight: 700, fontSize: 15 }}><span>Niveau {user.level}</span><span>{user.xp_in_level} / {user.xp_per_level} XP</span></span>
        <span className="bar"><span style={{ width: `${(user.xp_in_level / user.xp_per_level) * 100}%` }} /></span>
        <span style={{ fontSize: 13 }}>Encore {missing} XP</span>
      </div>
      <div className="tiles">
        {CATALOGUE.map((b) => {
          const has = user.badges.includes(b.nom);
          return (
            <div key={b.nom} className={`tile ${has ? "gained" : "locked"}`}>
              <div style={{ fontSize: 12, fontWeight: 700 }}>{has ? "Gagné" : "À débloquer"}</div>
              <div style={{ fontFamily: "Bricolage Grotesque", fontWeight: 800, fontSize: 18, lineHeight: 1.15 }}>{b.nom}</div>
              <div style={{ fontSize: 13, lineHeight: 1.35 }}>{b.how}</div>
            </div>
          );
        })}
      </div>
      <div className="row pg-bottom" style={{ gap: 14 }}>
        <Ripo mood="win" size={84} />
        <div className="bubble">{gained} badge{gained > 1 ? "s" : ""} gagné{gained > 1 ? "s" : ""}. Le niveau {user.level + 1} t’attend !</div>
      </div>
      <div className="card violet" style={{ borderRadius: 20, boxShadow: "none", padding: "16px 18px", gap: 0 }}>
        <div className="small">Au niveau {user.level + 1}</div>
        <div style={{ fontFamily: "Bricolage Grotesque", fontWeight: 800, fontSize: 20 }}>Un nouveau thème de couleurs</div>
      </div>
    </Phone>
  );
}
