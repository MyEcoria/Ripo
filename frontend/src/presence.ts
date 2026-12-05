import { useEffect, useRef, useState } from "react";

/**
 * Résumé d'une manche envoyé au serveur : seulement des proportions.
 * Les mesures des capteurs restent sur le téléphone, et la caméra n'est jamais utilisée.
 */
export interface Presence { hand: number | null; facing: number | null; hidden_ms: number }

const WINDOW_MS = 500;
/** Rotation moyenne (°/s) au-dessus de laquelle le téléphone tremble : il est tenu en main. */
const TREMOR_DEG = 0.3;
/** Sans gyroscope : écart-type de l'accélération (m/s²) d'un téléphone tenu en main. */
const TREMOR_ACC = 0.03;
/** Part de la gravité sur l'axe de l'écran au-delà de laquelle le téléphone est à plat (table). */
const FLAT = 0.93;
/** Fenêtres ratées d'affilée avant d'avertir l'élève (2 s). */
const WARN_AFTER = 4;
/** Il faut des mesures sur au moins cette part des fenêtres pour juger. */
const MIN_SENSED = 0.3;

const mean = (xs: number[]) => xs.reduce((a, b) => a + b, 0) / xs.length;
const std = (xs: number[]) => { const m = mean(xs); return Math.sqrt(mean(xs.map((x) => (x - m) ** 2))); };

/** Sur iPhone, l'accès aux capteurs de mouvement se demande lors d'un appui de l'élève. */
export async function askMotion() {
  const D = (window as any).DeviceMotionEvent;
  if (typeof D?.requestPermission === "function") {
    try { await D.requestPermission(); } catch { /* refusé : la manche sera « non vérifiée » */ }
  }
}

interface Totals { windows: number; sensed: number; hand: number; facing: number; hiddenMs: number; hiddenAt: number }
const fresh = (): Totals => ({ windows: 0, sensed: 0, hand: 0, facing: 0, hiddenMs: 0, hiddenAt: 0 });

/** Une fenêtre de mesures : le téléphone tremble-t-il (en main) et l'écran est-il levé (face à l'élève) ? */
function judge(rot: number[], mags: number[], tilts: number[]) {
  const hand = rot.length >= 3 ? mean(rot) > TREMOR_DEG : std(mags) > TREMOR_ACC;
  return { hand, facing: mean(tilts) < FLAT };
}

/**
 * Observe les capteurs de mouvement tant que `active` est vrai (une manche).
 * `warning` invite l'élève à reprendre son téléphone en main ; `report()` donne le résumé de la manche.
 */
export function usePresence(active: boolean) {
  const [warning, setWarning] = useState("");
  const totals = useRef<Totals>(fresh());

  useEffect(() => {
    if (!active) return;
    const t = (totals.current = fresh());
    let rot: number[] = [], mags: number[] = [], tilts: number[] = [];
    let misses = 0;
    let clearLeft = 0;

    const onMotion = (e: DeviceMotionEvent) => {
      const r = e.rotationRate;
      if (r && r.alpha != null && r.beta != null && r.gamma != null) rot.push(Math.hypot(r.alpha, r.beta, r.gamma));
      const g = e.accelerationIncludingGravity;
      if (g && g.x != null && g.y != null && g.z != null) {
        const m = Math.hypot(g.x, g.y, g.z);
        if (m > 1) { mags.push(m); tilts.push(Math.abs(g.z) / m); }
      }
    };
    const tick = setInterval(() => {
      if (!document.hidden) {
        t.windows++;
        if (mags.length >= 3) {
          t.sensed++;
          const w = judge(rot, mags, tilts);
          t.hand += +w.hand;
          t.facing += +w.facing;
          misses = w.hand && w.facing ? 0 : misses + 1;
          if (misses === 0 && !clearLeft) setWarning("");
          else if (misses >= WARN_AFTER) setWarning(!w.hand ? "Prends ton téléphone en main." : "Lève ton téléphone face à toi.");
        }
      }
      rot = []; mags = []; tilts = [];
    }, WINDOW_MS);
    const onVisibility = () => {
      if (document.hidden) { t.hiddenAt = Date.now(); return; }
      if (!t.hiddenAt) return;
      t.hiddenMs += Date.now() - t.hiddenAt;
      t.hiddenAt = 0;
      setWarning("Reste dans l’application pendant le jeu.");
      clearTimeout(clearLeft);
      clearLeft = window.setTimeout(() => { clearLeft = 0; setWarning(""); }, 4000);
    };

    window.addEventListener("devicemotion", onMotion);
    document.addEventListener("visibilitychange", onVisibility);
    return () => {
      clearInterval(tick);
      clearTimeout(clearLeft);
      window.removeEventListener("devicemotion", onMotion);
      document.removeEventListener("visibilitychange", onVisibility);
      setWarning("");
    };
  }, [active]);

  /** Résumé de la manche en cours (proportions arrondies), à joindre à la réponse. */
  const report = (): Presence => {
    const t = totals.current;
    const hidden_ms = t.hiddenMs + (t.hiddenAt ? Date.now() - t.hiddenAt : 0);
    const ok = t.sensed >= 2 && t.sensed >= t.windows * MIN_SENSED;
    const share = (n: number) => (ok ? Math.round((n / t.sensed) * 100) / 100 : null);
    return { hand: share(t.hand), facing: share(t.facing), hidden_ms: Math.round(hidden_ms) };
  };

  return { warning, report };
}
