import { Link } from "react-router-dom";
import type { ReactNode } from "react";

export type Mood = "happy" | "angry" | "hunt" | "win";

/** Ripo, la mascotte. L'humeur ne change que le visage. */
export function Ripo({ mood = "happy", size = 76 }: { mood?: Mood; size?: number }) {
  const confetti = mood === "win";
  return (
    <svg aria-hidden="true" width={size} height={size} viewBox="0 0 200 200" style={{ flex: "none" }}>
      {confetti && (
        <>
          <circle cx="28" cy="22" r="6" fill="#FFD23F" />
          <circle cx="176" cy="14" r="5" fill="#FF9DBB" />
          <rect x="152" y="36" width="9" height="9" rx="2" transform="rotate(20 152 36)" fill="#CFE0FF" />
        </>
      )}
      <path d="M62 60 L72 28 L88 48 L100 22 L112 48 L128 28 L138 60 Z" fill="#FFD23F" stroke="#17132E" strokeWidth="4" strokeLinejoin="round" />
      <path d="M160 130 Q188 128 196 152 Q190 168 170 160 Q178 148 158 150 Z" fill="#5B3DF5" stroke="#17132E" strokeWidth="4" strokeLinejoin="round" />
      <ellipse cx="32" cy="124" rx="12" ry="8" transform="rotate(30 32 124)" fill="#5B3DF5" stroke="#17132E" strokeWidth="4" />
      <ellipse cx="168" cy="124" rx="12" ry="8" transform="rotate(-30 168 124)" fill="#5B3DF5" stroke="#17132E" strokeWidth="4" />
      <ellipse cx="100" cy="110" rx="66" ry="70" fill="#5B3DF5" stroke="#17132E" strokeWidth="4" />
      <ellipse cx="100" cy="152" rx="36" ry="26" fill="#E4DEFF" />
      <path d="M44 88 Q48 62 70 52" fill="none" stroke="#FFFFFF" strokeOpacity="0.4" strokeWidth="6" strokeLinecap="round" />
      <ellipse cx="72" cy="180" rx="22" ry="11" fill="#5B3DF5" stroke="#17132E" strokeWidth="4" />
      <ellipse cx="128" cy="180" rx="22" ry="11" fill="#5B3DF5" stroke="#17132E" strokeWidth="4" />
      <ellipse cx="58" cy="106" rx="10" ry="7" fill="#FF9DBB" />
      <ellipse cx="142" cy="106" rx="10" ry="7" fill="#FF9DBB" />
      {mood === "win" ? (
        <>
          <path d="M62 84 Q76 66 90 84" fill="none" stroke="#17132E" strokeWidth="6" strokeLinecap="round" />
          <path d="M110 84 Q124 66 138 84" fill="none" stroke="#17132E" strokeWidth="6" strokeLinecap="round" />
          <path d="M78 102 Q100 152 122 102 Z" fill="#17132E" stroke="#17132E" strokeWidth="4" strokeLinejoin="round" />
          <path d="M90 126 Q100 116 110 126 Q100 140 90 126 Z" fill="#FF5C8A" />
        </>
      ) : mood === "angry" ? (
        <>
          <ellipse cx="76" cy="86" rx="10" ry="12" fill="#17132E" />
          <ellipse cx="124" cy="86" rx="10" ry="12" fill="#17132E" />
          <circle cx="79" cy="81" r="3.5" fill="#FFFFFF" />
          <circle cx="127" cy="81" r="3.5" fill="#FFFFFF" />
          <path d="M58 66 L92 76" fill="none" stroke="#17132E" strokeWidth="6" strokeLinecap="round" />
          <path d="M142 66 L108 76" fill="none" stroke="#17132E" strokeWidth="6" strokeLinecap="round" />
          <path d="M80 114 Q100 130 122 108" fill="none" stroke="#17132E" strokeWidth="5" strokeLinecap="round" />
        </>
      ) : mood === "hunt" ? (
        <>
          <ellipse cx="76" cy="84" rx="10" ry="14" fill="#17132E" />
          <ellipse cx="124" cy="84" rx="10" ry="14" fill="#17132E" />
          <circle cx="80" cy="77" r="4" fill="#FFFFFF" />
          <circle cx="128" cy="77" r="4" fill="#FFFFFF" />
          <path d="M62 68 Q76 62 90 70" fill="none" stroke="#17132E" strokeWidth="5" strokeLinecap="round" />
          <path d="M110 64 Q124 52 138 60" fill="none" stroke="#17132E" strokeWidth="5" strokeLinecap="round" />
          <path d="M90 118 Q100 110 112 116" fill="none" stroke="#17132E" strokeWidth="5" strokeLinecap="round" />
        </>
      ) : (
        <>
          <ellipse cx="76" cy="80" rx="10" ry="14" fill="#17132E" />
          <ellipse cx="124" cy="80" rx="10" ry="14" fill="#17132E" />
          <circle cx="79" cy="74" r="3.5" fill="#FFFFFF" />
          <circle cx="127" cy="74" r="3.5" fill="#FFFFFF" />
          <path d="M82 106 Q100 136 118 106 Z" fill="#17132E" stroke="#17132E" strokeWidth="4" strokeLinejoin="round" />
          <path d="M92 120 Q100 112 108 120 Q100 130 92 120 Z" fill="#FF5C8A" />
        </>
      )}
      <ellipse cx="92" cy="96" rx="2.5" ry="3.5" fill="#17132E" />
      <ellipse cx="108" cy="96" rx="2.5" ry="3.5" fill="#17132E" />
    </svg>
  );
}

export function Back({ to, light }: { to: string; light?: boolean }) {
  return (
    <Link to={to} className="back" aria-label="Retour">
      <svg aria-hidden="true" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke={light ? "#fff" : "#17132E"} strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round">
        <path d="M15 18l-6-6 6-6" />
      </svg>
    </Link>
  );
}

export function Heart({ full }: { full: boolean }) {
  return (
    <svg aria-hidden="true" width="26" height="26" viewBox="0 0 24 24" fill={full ? "#FF5C8A" : "#FFFFFF"} stroke="#17132E" strokeWidth="2" strokeLinejoin="round">
      <path d="M12 21C5 16 2 12 2 8.5 2 5.5 4.5 3 7.5 3c2 0 3.5 1 4.5 2.5C13 4 14.5 3 16.5 3 19.5 3 22 5.5 22 8.5 22 12 19 16 12 21z" />
    </svg>
  );
}

export function XpCard({ xp, level, inLevel, per }: { xp?: number; level: number; inLevel: number; per: number }) {
  void xp;
  return (
    <Link to="/eleve/recompenses" className="card" style={{ gap: 8 }}>
      <span className="row between" style={{ fontWeight: 700, fontSize: 15 }}>
        <span>Niveau {level}</span>
        <span>
          {inLevel} / {per} XP
        </span>
      </span>
      <span className="bar">
        <span style={{ width: `${(inLevel / per) * 100}%` }} />
      </span>
      <span className="small" style={{ fontWeight: 400 }}>Mes récompenses →</span>
    </Link>
  );
}

/** `page` choisit la mise en page desktop : "split" (colonnes), "stage" (contenu centré). */
export function Phone({ children, tone, page }: { children: ReactNode; tone?: "dark" | "violet"; page?: string }) {
  return (
    <div className={`shell ${tone ?? ""}`}>
      <main className={`phone ${page ?? ""}`}>{children}</main>
    </div>
  );
}

export function AuthHero() {
  return (
    <aside className="auth-hero" aria-hidden="true">
      <Ripo size={220} mood="win" />
      <div className="logo" style={{ fontSize: 40, lineHeight: 1.1 }}>Défi puis réplique</div>
      <p>Photographie ta copie, relève le duel, chasse les erreurs. Révise en jouant avec Ripo.</p>
    </aside>
  );
}

export function Loading() {
  return (
    <div className="phone center" style={{ justifyContent: "center", minHeight: "60vh" }}>
      <Ripo size={90} />
      <div style={{ fontWeight: 700 }}>Chargement…</div>
    </div>
  );
}

export function TeacherBar({ name, current }: { name: string; current?: "devoir" | "classe" | "profil" | "accueil" }) {
  return (
    <div className="topbar">
      <div className="logo">Défi puis réplique · Espace professeur</div>
      <div className="row wrap">
        <Link to="/prof" className={`nav ${current === "accueil" ? "on" : ""}`}>Accueil</Link>
        <Link to="/prof/profil" className={`nav ${current === "profil" ? "on" : ""}`}>{name}</Link>
        <Link to="/prof/classe" className={`nav ${current === "classe" ? "on" : ""}`}>Créer une classe</Link>
        <Link to="/prof/devoir" className={`nav ${current === "devoir" ? "on" : ""}`}>Nouveau devoir</Link>
      </div>
    </div>
  );
}
