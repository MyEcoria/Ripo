import { useEffect, useState } from "react";
import { Link } from "react-router-dom";
import { api, formatDate, type Assignment } from "../api";
import { useAuth } from "../auth";
import { Loading, Phone, Ripo, XpCard } from "../ui";

export default function Devoirs() {
  const { user, logout, refresh } = useAuth();
  const [list, setList] = useState<Assignment[] | null>(null);

  useEffect(() => {
    refresh();
    api<Assignment[]>("/assignments").then(setList);
  }, []);

  if (!list || !user) return <Loading />;
  const [next, ...others] = list;

  return (
    <Phone>
      <div className="row between">
        <div className="logo" style={{ fontSize: 17 }}>Défi puis réplique</div>
        <div className="chip">Série : {user.streak}</div>
      </div>
      <XpCard level={user.level} inLevel={user.xp_in_level} per={user.xp_per_level} />
      <div className="row" style={{ gap: 14 }}>
        <Ripo size={76} />
        <div className="bubble">
          {next ? `Salut ${user.name.split(" ")[0]} ! « ${next.kind} » pour ${formatDate(next.due)}. On s’entraîne ?` : "Aucun devoir pour l’instant. Profites-en !"}
        </div>
      </div>
      <h1 style={{ fontSize: 30 }}>Mes devoirs</h1>
      {next && (
        <div className="card violet">
          <div className="small">{next.teacher_name} · {next.kind} · {formatDate(next.due)}</div>
          <div style={{ fontFamily: "Bricolage Grotesque", fontWeight: 700, fontSize: 21, lineHeight: 1.2 }}>{next.title}</div>
          <Link className="btn" to={`/eleve/devoir/${next.id}/photos`}>{next.has_submission ? "1. Refaire ma copie" : "1. Photographier ma copie"}</Link>
          {next.has_submission ? (
            <Link className="btn yellow" to={`/eleve/devoir/${next.id}/jeux`}>2. Jouer, quand je veux</Link>
          ) : (
            <div className="small" style={{ fontWeight: 400 }}>Les jeux se débloquent après l’envoi de ta copie.</div>
          )}
        </div>
      )}
      {others.map((a) => (
        <Link key={a.id} to={`/eleve/devoir/${a.id}/photos`} className="card">
          <div className="small">{a.kind} · {formatDate(a.due)}</div>
          <div style={{ fontWeight: 700, fontSize: 16 }}>{a.title}</div>
        </Link>
      ))}
      <button className="link" onClick={logout} style={{ marginTop: "auto" }}>Me déconnecter</button>
    </Phone>
  );
}
