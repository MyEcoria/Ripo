import { Navigate, Route, Routes } from "react-router-dom";
import type { ReactElement } from "react";
import { useAuth } from "./auth";
import { Loading } from "./ui";
import Connexion from "./pages/Connexion";
import { ConfirmerApp, ConfirmerProf } from "./pages/Confirmer";
import Inscription from "./pages/Inscription";
import ProfProfil from "./pages/ProfProfil";
import ProfMonProfil from "./pages/ProfMonProfil";
import ProfDevoir from "./pages/ProfDevoir";
import ProfClasse from "./pages/ProfClasse";
import ProfEleves from "./pages/ProfEleves";
import Suivi from "./pages/Suivi";
import EleveMobile from "./pages/EleveMobile";

/** Réserve une page aux professeurs ; une session élève en cache voit la page d'information. */
function Guard({ children }: { children: ReactElement }) {
  const { user, loading } = useAuth();
  if (loading) return <Loading />;
  if (!user) return <Navigate to="/connexion" replace />;
  if (user.role !== "teacher") return <EleveMobile />;
  return children;
}

function Home() {
  const { user, loading } = useAuth();
  if (loading) return <Loading />;
  if (!user) return <Navigate to="/connexion" replace />;
  if (user.role !== "teacher") return <EleveMobile />;
  return <Navigate to="/prof" replace />;
}

export default function App() {
  const t = (el: ReactElement) => <Guard>{el}</Guard>;
  return (
    <Routes>
      <Route path="/" element={<Home />} />
      <Route path="/connexion" element={<Connexion />} />
      <Route path="/inscription" element={<Inscription />} />
      <Route path="/confirmer" element={<ConfirmerProf />} />
      <Route path="/app/confirmer" element={<ConfirmerApp />} />
      <Route path="/prof" element={t(<ProfProfil />)} />
      <Route path="/prof/profil" element={t(<ProfMonProfil />)} />
      <Route path="/prof/devoir" element={t(<ProfDevoir />)} />
      <Route path="/prof/classe" element={t(<ProfClasse />)} />
      <Route path="/prof/classe/:id" element={t(<ProfEleves />)} />
      <Route path="/prof/suivi/:id" element={t(<Suivi />)} />
      <Route path="*" element={<Navigate to="/" replace />} />
    </Routes>
  );
}
