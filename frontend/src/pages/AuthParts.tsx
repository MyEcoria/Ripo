import type { ReactNode } from "react";
import { Ripo } from "../ui";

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
