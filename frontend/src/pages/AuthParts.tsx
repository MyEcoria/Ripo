import type { ReactNode } from "react";
import { Ripo } from "../ui";

export type Role = "student" | "teacher";

const validEmail = /^[^\s@]+@[^\s@]+\.[^\s@]{2,}$/;

/** Vrai si l'adresse a une forme valide (même règle que la maquette). */
export const isEmail = (v: string) => validEmail.test(v.trim());

/** Colonne centrée commune à Connexion et Inscription : logo, titre + Ripo, carte blanche. */
export function AuthFrame({ title, children, footer }: { title: string; children: ReactNode; footer: ReactNode }) {
  return (
    <div className="auth-page">
      <div className="auth-col">
        <div className="logo">Défi puis réplique</div>
        <div className="auth-head">
          <h1>{title}</h1>
          <Ripo size={96} />
        </div>
        {children}
        <div className="auth-foot">{footer}</div>
      </div>
    </div>
  );
}

/** Choix « Je suis » Élève / Professeur. */
export function RoleToggle({ role, onChange }: { role: Role; onChange: (r: Role) => void }) {
  const items: [Role, string][] = [["student", "Élève"], ["teacher", "Professeur"]];
  return (
    <div className="col" style={{ gap: 8 }}>
      <div style={{ fontWeight: 700 }}>Je suis</div>
      <div className="row wrap">
        {items.map(([r, nom]) => (
          <button key={r} type="button" className={`toggle role ${role === r ? "on" : ""}`} aria-pressed={role === r} onClick={() => onChange(r)}>{nom}</button>
        ))}
      </div>
    </div>
  );
}
