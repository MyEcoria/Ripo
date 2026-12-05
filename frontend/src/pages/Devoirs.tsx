import { useEffect, useState } from "react";
import { Link } from "react-router-dom";
import { api, formatDate, type Assignment } from "../api";
import { useAuth } from "../auth";
import { Loading, Phone, Ripo, XpCard } from "../ui";

export default function Devoirs() {
  const { user, logout, refresh } = useAuth();
  const [list, setList] = useState<Assignment[] | null>(null);
  const [error, setError] = useState("");

  useEffect(() => {
    refresh();
    api<Assignment[]>("/assignments").then(setList).catch((e) => setError(e.message));
  }, []);

  if (error) return <Phone><div className="err">{error}</div></Phone>;
  if (!list || !user) return <Loading />;
  const [next, ...others] = list;

  return (
    <Phone page="duo">
      <div className="row between pg-head">
        <div className="logo" style={{ fontSize: 17 }}>Défi puis réplique</div>
        <div className="chip">Série : {user.streak}</div>
      </div>
      <aside className="pg-side">
      <XpCard level={user.level} inLevel={user.xp_in_level} per={user.xp_per_level} />
      <div className="row" style={{ gap: 14 }}>
        <Ripo size={76} />
        <div className="bubble">
          {next ? `Salut ${user.name.split(" ")[0]} ! « ${next.kind} » pour ${formatDate(next.due)}. On s’entraîne ?` : "Aucun devoir pour l’instant. Profites-en !"}
        </div>
      </div>
      </aside>
      <section className="pg-main">
      <h1 style={{ fontSize: 30 }}>Mes devoirs</h1>
      {next && (
        <div className="card violet">
          <div className="small">{next.teacher_name} · {next.kind} · {formatDate(next.due)}</div>
          <div style={{ fontFamily: "Bricolage Grotesque", fontWeight: 700, fontSize: 21, lineHeight: 1.2 }}>{next.title}</div>
          <Link className="btn" to={`/eleve/devoir/${next.id}/photos`}>{next.has_submission ? "1. Refaire ma copie" : "1. Photographier ma copie"}</Link>
          {next.has_submission ? (
            <Link className="btn yellow flat" to={`/eleve/devoir/${next.id}/jeux`}>2. Jouer, quand je veux</Link>
          ) : (
            <div className="small" style={{ fontWeight: 400 }}>Les jeux se débloquent après l’envoi de ta copie.</div>
          )}
        </div>
      )}
      {[...new Set(others.map((a) => a.class_name))].map((cn) => (
        <div key={cn} className="col" style={{ gap: 10 }}>
          <h2>{cn}</h2>
          <div className="cards">
            {others.filter((a) => a.class_name === cn).map((a) => (
              <Link key={a.id} to={`/eleve/devoir/${a.id}/photos`} className="card" style={{ gap: 4 }}>
                <div className="small">{a.kind} · {formatDate(a.due)}</div>
                <div style={{ fontWeight: 700, fontSize: 16 }}>{a.title}</div>
              </Link>
            ))}
          </div>
        </div>
      ))}
      </section>
      <button className="link pg-logout" onClick={logout}>Me déconnecter</button>
    </Phone>
  );
}
