import { Navigate } from "react-router-dom";

/** L'ancienne page « Mon profil » est fusionnée dans le profil du professeur (/prof). */
export default function ProfMonProfil() {
  return <Navigate to="/prof" replace />;
}
