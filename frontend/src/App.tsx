import { Navigate, Route, Routes } from "react-router-dom";
import type { ReactElement } from "react";
import { useAuth } from "./auth";
import { Loading } from "./ui";
import Connexion from "./pages/Connexion";
import Inscription from "./pages/Inscription";
import Devoirs from "./pages/Devoirs";
import Photos from "./pages/Photos";
import Jeux from "./pages/Jeux";
import Duel from "./pages/Duel";
import Chasse from "./pages/Chasse";
import Coffre from "./pages/Coffre";
import Recompenses from "./pages/Recompenses";
import ProfProfil from "./pages/ProfProfil";
import ProfMonProfil from "./pages/ProfMonProfil";
import ProfDevoir from "./pages/ProfDevoir";
import ProfClasse from "./pages/ProfClasse";
import Suivi from "./pages/Suivi";

function Guard({ role, children }: { role: "student" | "teacher"; children: ReactElement }) {
  const { user, loading } = useAuth();
  if (loading) return <Loading />;
  if (!user) return <Navigate to="/connexion" replace />;
  if (user.role !== role) return <Navigate to={user.role === "teacher" ? "/prof" : "/eleve"} replace />;
  return children;
}

function Home() {
  const { user, loading } = useAuth();
  if (loading) return <Loading />;
  if (!user) return <Navigate to="/connexion" replace />;
  return <Navigate to={user.role === "teacher" ? "/prof" : "/eleve"} replace />;
}

export default function App() {
  const s = (el: ReactElement) => <Guard role="student">{el}</Guard>;
  const t = (el: ReactElement) => <Guard role="teacher">{el}</Guard>;
  return (
    <Routes>
      <Route path="/" element={<Home />} />
      <Route path="/connexion" element={<Connexion />} />
      <Route path="/inscription" element={<Inscription />} />
      <Route path="/eleve" element={s(<Devoirs />)} />
      <Route path="/eleve/recompenses" element={s(<Recompenses />)} />
      <Route path="/eleve/devoir/:id/photos" element={s(<Photos />)} />
      <Route path="/eleve/devoir/:id/jeux" element={s(<Jeux />)} />
      <Route path="/eleve/devoir/:id/duel" element={s(<Duel />)} />
      <Route path="/eleve/devoir/:id/chasse" element={s(<Chasse />)} />
      <Route path="/eleve/devoir/:id/coffre" element={s(<Coffre />)} />
      <Route path="/prof" element={t(<ProfProfil />)} />
      <Route path="/prof/profil" element={t(<ProfMonProfil />)} />
      <Route path="/prof/devoir" element={t(<ProfDevoir />)} />
      <Route path="/prof/classe" element={t(<ProfClasse />)} />
      <Route path="/prof/suivi/:id" element={t(<Suivi />)} />
      <Route path="*" element={<Navigate to="/" replace />} />
    </Routes>
  );
}
