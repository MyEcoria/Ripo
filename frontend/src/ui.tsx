import { Link } from "react-router-dom";
import { useEffect, type ReactNode } from "react";
import { useAuth } from "./auth";

export type Mood = "happy" | "duel" | "win" | "think" | "oops";

const INK = "#17132E";
const VIOLET = "#5B3DF5";
const line = { fill: "none", stroke: INK, strokeLinecap: "round" } as const;

/** Bras (ellipses) selon l'humeur. */
function Arms({ mood }: { mood: Mood }) {
  const arm = { fill: VIOLET, stroke: INK, strokeWidth: 4 };
  if (mood === "duel") {
    return (
      <>
        <ellipse cx="32" cy="124" rx="12" ry="8" transform="rotate(30 32 124)" {...arm} />
        <ellipse cx="184" cy="78" rx="14" ry="10" transform="rotate(-50 184 78)" {...arm} />
      </>
    );
  }
  if (mood === "win") {
    return (
      <>
        <ellipse cx="22" cy="78" rx="14" ry="10" transform="rotate(-55 22 78)" {...arm} />
        <ellipse cx="178" cy="78" rx="14" ry="10" transform="rotate(55 178 78)" {...arm} />
      </>
    );
  }
  const y = mood === "oops" ? 136 : 124;
  const r = mood === "oops" ? 60 : 30;
  return (
    <>
      <ellipse cx="32" cy={y} rx="12" ry="8" transform={`rotate(${r} 32 ${y})`} {...arm} />
      <ellipse cx="168" cy={y} rx="12" ry="8" transform={`rotate(-${r} 168 ${y})`} {...arm} />
    </>
  );
}

/** Joues, yeux, narines et bouche selon l'humeur. */
function Face({ mood }: { mood: Mood }) {
  const eye = { fill: INK };
  const glint = { fill: "#FFFFFF" };
  const nose = (y: number) => (
    <>
      <ellipse cx="92" cy={y} rx="2.5" ry="3.5" fill={INK} />
      <ellipse cx="108" cy={y} rx="2.5" ry="3.5" fill={INK} />
    </>
  );
  if (mood === "duel") {
    return (
      <>
        <ellipse cx="58" cy="108" rx="10" ry="7" fill="#FF9DBB" />
        <ellipse cx="142" cy="108" rx="10" ry="7" fill="#FF9DBB" />
        <ellipse cx="76" cy="86" rx="10" ry="12" {...eye} />
        <ellipse cx="124" cy="86" rx="10" ry="12" {...eye} />
        <circle cx="79" cy="81" r="3.5" {...glint} />
        <circle cx="127" cy="81" r="3.5" {...glint} />
        <path d="M58 66 L92 76" {...line} strokeWidth="6" />
        <path d="M142 66 L108 76" {...line} strokeWidth="6" />
        {nose(98)}
        <path d="M80 114 Q100 130 122 108" {...line} strokeWidth="5" />
      </>
    );
  }
  if (mood === "win") {
    return (
      <>
        <ellipse cx="56" cy="106" rx="10" ry="7" fill="#FF9DBB" />
        <ellipse cx="144" cy="106" rx="10" ry="7" fill="#FF9DBB" />
        <path d="M62 84 Q76 66 90 84" {...line} strokeWidth="6" />
        <path d="M110 84 Q124 66 138 84" {...line} strokeWidth="6" />
        {nose(94)}
        <path d="M78 102 Q100 152 122 102 Z" fill={INK} stroke={INK} strokeWidth="4" strokeLinejoin="round" />
        <path d="M90 126 Q100 116 110 126 Q100 140 90 126 Z" fill="#FF5C8A" />
        <path d="M84 104 L90 112 L96 104 Z" fill="#FFFFFF" />
        <path d="M104 104 L110 112 L116 104 Z" fill="#FFFFFF" />
      </>
    );
  }
  if (mood === "think") {
    return (
      <>
        <ellipse cx="58" cy="106" rx="10" ry="7" fill="#FF9DBB" />
        <ellipse cx="142" cy="106" rx="10" ry="7" fill="#FF9DBB" />
        <ellipse cx="76" cy="84" rx="10" ry="14" {...eye} />
        <ellipse cx="124" cy="84" rx="10" ry="14" {...eye} />
        <circle cx="80" cy="77" r="4" {...glint} />
        <circle cx="128" cy="77" r="4" {...glint} />
        <path d="M62 68 Q76 62 90 70" {...line} strokeWidth="5" />
        <path d="M110 64 Q124 52 138 60" {...line} strokeWidth="5" />
        {nose(98)}
        <path d="M90 118 Q100 110 112 116" {...line} strokeWidth="5" />
        <text x="148" y="46" fontFamily="Bricolage Grotesque, sans-serif" fontWeight="800" fontSize="46" fill="#FFD23F" stroke={INK} strokeWidth="4" paintOrder="stroke" strokeLinejoin="round">?</text>
      </>
    );
  }
  if (mood === "oops") {
    return (
      <>
        <ellipse cx="58" cy="108" rx="10" ry="7" fill="#FF9DBB" fillOpacity="0.7" />
        <ellipse cx="142" cy="108" rx="10" ry="7" fill="#FF9DBB" fillOpacity="0.7" />
        <ellipse cx="76" cy="88" rx="10" ry="13" {...eye} />
        <ellipse cx="124" cy="88" rx="10" ry="13" {...eye} />
        <circle cx="79" cy="82" r="4" {...glint} />
        <circle cx="127" cy="82" r="4" {...glint} />
        <path d="M60 76 L90 66" {...line} strokeWidth="5" />
        <path d="M110 66 L140 76" {...line} strokeWidth="5" />
        {nose(100)}
        <path d="M86 126 Q100 112 114 126" {...line} strokeWidth="5" />
        <path d="M66 110 Q58 124 66 130 Q74 124 66 110 Z" fill="#CFE0FF" stroke={INK} strokeWidth="2.5" strokeLinejoin="round" />
      </>
    );
  }
  return (
    <>
      <ellipse cx="58" cy="106" rx="10" ry="7" fill="#FF9DBB" />
      <ellipse cx="142" cy="106" rx="10" ry="7" fill="#FF9DBB" />
      <ellipse cx="76" cy="80" rx="10" ry="14" {...eye} />
      <ellipse cx="124" cy="80" rx="10" ry="14" {...eye} />
      <circle cx="79" cy="74" r="3.5" {...glint} />
      <circle cx="127" cy="74" r="3.5" {...glint} />
      {nose(92)}
      <path d="M82 106 Q100 136 118 106 Z" fill={INK} stroke={INK} strokeWidth="4" strokeLinejoin="round" />
      <path d="M92 120 Q100 112 108 120 Q100 130 92 120 Z" fill="#FF5C8A" />
      <path d="M87 108 L92 115 L97 108 Z" fill="#FFFFFF" />
      <path d="M103 108 L108 115 L113 108 Z" fill="#FFFFFF" />
    </>
  );
}

/** Ripo, la mascotte : le corps est commun, l'humeur change visage, bras et décor. */
export function Ripo({ mood = "happy", size = 76 }: { mood?: Mood; size?: number }) {
  const body = { fill: VIOLET, stroke: INK, strokeWidth: 4 };
  return (
    <svg aria-hidden="true" width={size} height={size} viewBox="0 0 200 200" style={{ flex: "none", maxWidth: "100%" }}>
      {mood === "win" && (
        <>
          <circle cx="28" cy="22" r="6" fill="#FFD23F" />
          <circle cx="176" cy="14" r="5" fill="#FF9DBB" />
          <rect x="152" y="36" width="9" height="9" rx="2" transform="rotate(20 152 36)" fill="#CFE0FF" />
          <rect x="40" y="6" width="9" height="9" rx="2" transform="rotate(-20 40 6)" fill="#FF9DBB" />
          <circle cx="192" cy="46" r="4" fill="#FFD23F" />
          <circle cx="8" cy="50" r="4" fill="#CFE0FF" />
        </>
      )}
      <path d="M62 60 L72 28 L88 48 L100 22 L112 48 L128 28 L138 60 Z" fill="#FFD23F" stroke={INK} strokeWidth="4" strokeLinejoin="round" />
      <path d="M160 130 Q188 128 196 152 Q190 168 170 160 Q178 148 158 150 Z" {...body} strokeLinejoin="round" />
      <Arms mood={mood} />
      <ellipse cx="100" cy="110" rx="66" ry="70" {...body} />
      <ellipse cx="100" cy="152" rx="36" ry="26" fill="#E4DEFF" />
      <path d="M44 88 Q48 62 70 52" fill="none" stroke="#FFFFFF" strokeOpacity="0.4" strokeWidth="6" strokeLinecap="round" />
      <ellipse cx="72" cy="180" rx="22" ry="11" {...body} />
      <ellipse cx="128" cy="180" rx="22" ry="11" {...body} />
      <Face mood={mood} />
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
const BAR_COLORS = { light: "#f5f3ff", dark: "#17132e", violet: "#5b3df5" } as const;

/** Colore la barre d'état du téléphone (PWA) comme le fond de la page, puis la remet en clair. */
function useBarColor(tone: keyof typeof BAR_COLORS) {
  useEffect(() => {
    const meta = document.querySelector('meta[name="theme-color"]');
    meta?.setAttribute("content", BAR_COLORS[tone]);
    return () => meta?.setAttribute("content", BAR_COLORS.light);
  }, [tone]);
}

export function Phone({ children, tone, page }: { children: ReactNode; tone?: "dark" | "violet"; page?: string }) {
  useBarColor(tone ?? "light");
  return (
    <div className={`shell ${tone ?? ""}`}>
      <main className={`phone ${page ?? ""}`}>{children}</main>
    </div>
  );
}

/** Écran d'attente ; `text` précise ce qui se prépare (par défaut « Chargement… »). */
export function Loading({ text = "Chargement…" }: { text?: string }) {
  return (
    <div className="phone center" style={{ justifyContent: "center", minHeight: "60vh" }} aria-live="polite">
      <Ripo size={90} mood="think" />
      <div style={{ fontWeight: 700 }}>{text}</div>
    </div>
  );
}

/** Barre de l'espace professeur : lien vers le profil (nom · matière) et "Nouveau devoir". */
export function TeacherBar({ current, hideOnPhone }: { current?: "profil" | "devoir"; hideOnPhone?: boolean }) {
  const { user } = useAuth();
  const label = user ? `${user.name} · ${user.subject}` : "";
  return (
    <div className={`topbar ${hideOnPhone ? "hide-sm" : ""}`}>
      <div className="logo">Défi puis réplique · Espace professeur</div>
      <div className="row wrap">
        <Link to="/prof" className={`nav ${current === "profil" ? "on" : ""}`} aria-current={current === "profil" ? "page" : undefined}>{label}</Link>
        <Link to="/prof/devoir" className={`nav ${current === "devoir" ? "on" : ""}`} aria-current={current === "devoir" ? "page" : undefined}>Nouveau devoir</Link>
      </div>
    </div>
  );
}
