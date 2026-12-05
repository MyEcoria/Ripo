import { useEffect, useState } from "react";
import { api, type ClassInfo } from "../api";
import { useAuth } from "../auth";
import { Loading, TeacherBar } from "../ui";

export default function ProfMonProfil() {
  const { user, logout } = useAuth();
  const [classes, setClasses] = useState<ClassInfo[] | null>(null);
  const [error, setError] = useState("");
  useEffect(() => {
    api<ClassInfo[]>("/classes").then(setClasses).catch((e) => setError(e.message));
  }, []);
  if (error && user) return <div className="desk"><TeacherBar name={user.name} current="profil" /><div className="err">{error}</div></div>;
  if (!classes || !user) return <Loading />;
  return (
    <div className="desk">
      <TeacherBar name={user.name} current="profil" />
      <h1 style={{ fontSize: 36, fontWeight: 800 }}>Mon profil</h1>
      <div className="col" style={{ gap: 14, maxWidth: 520 }}>
        <div className="card">
          <div className="small">Nom</div>
          <div style={{ fontWeight: 700, fontSize: 18 }}>{user.name}</div>
          <div className="small" style={{ marginTop: 8 }}>E-mail</div>
          <div style={{ fontWeight: 700 }}>{user.email}</div>
        </div>
        <h2>Mes classes</h2>
        {classes.map((c) => (
          <div key={c.id} className="card">
            <div style={{ fontWeight: 700 }}>{c.name}</div>
            <div className="muted">{c.students.length} élève{c.students.length > 1 ? "s" : ""}</div>
          </div>
        ))}
        <button className="link" onClick={logout}>Me déconnecter</button>
      </div>
    </div>
  );
}
