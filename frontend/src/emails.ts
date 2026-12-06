import { isEmail } from "./pages/AuthParts";

/**
 * Lit les adresses saisies (une ou plusieurs, séparées par espace, virgule ou point-virgule)
 * et garde celles qui ne sont pas encore dans `deja` (sans tenir compte des majuscules).
 * Renvoie un message d'erreur si la saisie est vide, invalide ou déjà connue.
 */
export function nouvellesAdresses(saisie: string, deja: string[]): { neufs: string[] } | { erreur: string } {
  const mots = saisie.split(/[\s,;]+/).filter(Boolean);
  if (!mots.length) return { erreur: "Écrivez l’adresse email d’un élève." };
  const mauvais = mots.find((m) => !isEmail(m));
  if (mauvais) return { erreur: "Adresse non valide : " + mauvais };
  const vus = new Set(deja.map((m) => m.toLowerCase()));
  const neufs: string[] = [];
  for (const m of mots) {
    const cle = m.toLowerCase();
    if (!vus.has(cle)) { vus.add(cle); neufs.push(m); }
  }
  if (!neufs.length) return { erreur: mots.length > 1 ? "Ces élèves sont déjà dans la classe." : "Cet élève est déjà dans la classe." };
  return { neufs };
}
