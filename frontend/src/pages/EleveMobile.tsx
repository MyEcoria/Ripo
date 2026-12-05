import { useAuth, MSG_ELEVE } from "../auth";
import { AuthFrame } from "./AuthParts";

/** Page simple pour une session élève restée en cache : message + bouton pour se déconnecter. */
export default function EleveMobile() {
  const { logout } = useAuth();
  return (
    <AuthFrame title="Espace professeur" footer={null}>
      <div className="auth-card">
        <div className="auth-help">{MSG_ELEVE}</div>
        <button className="btn yellow" type="button" onClick={logout}>Me déconnecter</button>
      </div>
    </AuthFrame>
  );
}
