import type { ReactNode } from "react";
import { Ripo } from "../ui";

/**
 * Vrai si l'adresse a une forme valide : une partie locale, un seul « @ », un domaine
 * avec un point, au moins deux caractères après le dernier point, et aucun espace.
 * Pas d'expression régulière à retour arrière : temps linéaire même sur une très longue saisie.
 */
export function isEmail(v: string): boolean {
  const s = v.trim();
  if (/\s/.test(s)) return false;
  const [local, domain, ...rest] = s.split("@");
  if (rest.length > 0 || !local || !domain) return false;
  const dot = domain.lastIndexOf(".");
  return dot > 0 && domain.length - dot - 1 >= 2;
}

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
