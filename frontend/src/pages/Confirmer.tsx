import { useEffect, useRef, useState } from "react";
import { Link, useSearchParams } from "react-router-dom";
import { post } from "../api";
import { AuthFrame } from "./AuthParts";

type Resultat =
  | { etat: "attente" }
  | { etat: "ok"; role: "student" | "teacher"; email: string }
  | { etat: "erreur"; message: string };

/**
 * Vérifie le lien (le serveur n'active pas le compte : il s'active à la connexion, avec le
 * mot de passe, pour qu'une adresse inscrite par quelqu'un d'autre ne lui soit jamais donnée).
 */
function useConfirmation(token: string | null, actif: boolean) {
  const [r, setR] = useState<Resultat>({ etat: "attente" });
  const fait = useRef(false);
  const confirmer = async () => {
    if (fait.current) return;
    fait.current = true;
    if (!token) return setR({ etat: "erreur", message: "Lien incomplet : ouvrez le lien reçu par email." });
    try {
      const res = await post<{ role: "student" | "teacher"; email: string }>("/auth/confirm", { token });
      setR({ etat: "ok", role: res.role, email: res.email });
    } catch (e) {
      setR({ etat: "erreur", message: (e as Error).message });
    }
  };
  useEffect(() => {
    if (actif) void confirmer();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [actif]);
  return { r, confirmer };
}

/** Page du lien de confirmation des professeurs : `/confirmer?token=…`. */
export function ConfirmerProf() {
  const [params] = useSearchParams();
  const token = params.get("token");
  const { r } = useConfirmation(token, true);
  return (
    <AuthFrame title={r.etat === "erreur" ? "Lien non valable" : "Confirmation de l’adresse"} footer={<Link to="/" style={{ fontWeight: 700 }}>Accueil</Link>}>
      <div className="auth-card" aria-live="polite">
        {r.etat === "attente" && <div>Confirmation en cours…</div>}
        {r.etat === "erreur" && <><div className="err">{r.message}</div><Link to="/connexion" className="btn yellow">Me connecter</Link></>}
        {r.etat === "ok" && (r.role === "teacher"
          ? <><div style={{ fontWeight: 700, fontSize: 22 }}>Adresse vérifiée !</div>
              <div className="auth-help">Dernière étape : connectez-vous pour activer votre compte professeur.</div>
              <Link to={`/connexion?${new URLSearchParams({ confirmer: token ?? "", email: r.email })}`} className="btn yellow">Me connecter</Link></>
          : <><div style={{ fontWeight: 700, fontSize: 22 }}>Adresse vérifiée !</div>
              <div className="auth-help">Ouvre ce lien sur le téléphone où l’app Ripo est installée pour activer ton compte.</div></>)}
      </div>
    </AuthFrame>
  );
}

/**
 * Page relais des élèves : `/app/confirmer?token=…`. Les messageries rendent rarement les liens
 * `ripo://` cliquables : l'email pointe ici, et cette page ouvre l'app, où l'élève se connecte
 * pour activer son compte.
 */
export function ConfirmerApp() {
  const [params] = useSearchParams();
  const token = params.get("token") ?? "";
  const lienApp = `ripo://app/confirmer?token=${encodeURIComponent(token)}`;

  useEffect(() => {
    if (token) window.location.href = lienApp;
  }, [token, lienApp]);

  return (
    <AuthFrame title="Confirmer mon adresse" footer={null}>
      <div className="auth-card">
        <div>Appuie sur le bouton pour ouvrir l’app Ripo et activer ton compte.</div>
        <a className="btn yellow" href={lienApp}>Ouvrir l’app Ripo</a>
        <div className="auth-help">Rien ne se passe ? Ouvre ce lien sur le téléphone où l’app Ripo est installée.</div>
      </div>
    </AuthFrame>
  );
}
