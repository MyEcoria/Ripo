const TOKEN = "ripo_token";

export class ApiError extends Error {
  status: number;
  constructor(message: string, status: number) {
    super(message);
    this.status = status;
  }
}

export const getToken = () => localStorage.getItem(TOKEN);
export const setToken = (t: string | null) =>
  t ? localStorage.setItem(TOKEN, t) : localStorage.removeItem(TOKEN);

export async function api<T = any>(path: string, opts: { method?: string; body?: unknown } = {}): Promise<T> {
  const token = getToken();
  const res = await fetch("/api" + path, {
    method: opts.method ?? (opts.body !== undefined ? "POST" : "GET"),
    headers: {
      ...(opts.body !== undefined ? { "Content-Type": "application/json" } : {}),
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
    },
    body: opts.body !== undefined ? JSON.stringify(opts.body) : undefined,
  });
  const data = await res.json().catch(() => ({}));
  if (!res.ok) throw new ApiError(data.error ?? "Une erreur est survenue.", res.status);
  return data as T;
}

export const post = <T = any>(path: string, body: unknown = {}) => api<T>(path, { method: "POST", body });

export interface User {
  id: string;
  name: string;
  email: string;
  role: "student" | "teacher";
  xp: number;
  level: number;
  xp_in_level: number;
  xp_per_level: number;
  streak: number;
  badges: string[];
  subject: string;
  school: string;
}

export interface Assignment {
  id: string;
  class_id: string;
  class_name: string;
  teacher_name: string;
  kind: string;
  title: string;
  instructions: string;
  due: string;
  duel: boolean;
  hunt: boolean;
  answer_mode: string;
  has_submission?: boolean;
  duel_done?: boolean;
  hunt_done?: boolean;
}

/** État d'un élève dans une classe (voir backend/src/classes.rs). */
export type MemberStatus = "invited" | "active" | "left" | "declined";

export interface ClassMember {
  email: string;
  name: string | null;
  /** L'élève a un compte (connu seulement après qu'il a accepté ; `name` aussi). */
  account: boolean;
  status: MemberStatus;
  /** Dates en secondes Unix. */
  invited_at: number;
  joined_at: number | null;
  left_at: number | null;
  /** Retiré par le professeur (sinon parti vers `to_class`). */
  removed: boolean;
  from_class: string | null;
  to_class: string | null;
}

export interface ClassInfo {
  id: string;
  name: string;
  subject: string;
  students: ClassMember[];
}

/** Élèves inscrits (invitation acceptée et toujours dans la classe). */
export const inscrits = (c: ClassInfo) => c.students.filter((s) => s.status === "active");

export const formatDate = (iso: string) =>
  iso ? new Date(iso + "T12:00:00").toLocaleDateString("fr-FR", { weekday: "long", day: "numeric", month: "long" }) : "";
