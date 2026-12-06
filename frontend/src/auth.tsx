import { createContext, useContext, useEffect, useState, type ReactNode } from "react";
import { api, ApiError, getToken, post, setToken, type User } from "./api";

export interface RegisterInput {
  first_name: string;
  last_name: string;
  email: string;
  password: string;
  role: "student" | "teacher";
  subject?: string;
  school?: string;
}

interface Ctx {
  user: User | null;
  loading: boolean;
  /** `confirmToken` : jeton du lien de confirmation, qui active le compte à cette connexion. */
  login: (email: string, password: string, confirmToken?: string) => Promise<User>;
  /** Crée le compte ; renvoie `null` si l'adresse doit d'abord être confirmée par email. */
  register: (b: RegisterInput) => Promise<User | null>;
  logout: () => void;
  refresh: () => Promise<void>;
}

const AuthCtx = createContext<Ctx>(null as unknown as Ctx);
export const useAuth = () => useContext(AuthCtx);

const USER = "ripo_user";

/** Message affiché quand un compte élève tente d'entrer sur le site. */
export const MSG_ELEVE = "Les élèves utilisent l'app mobile Ripo. Le site est réservé aux professeurs.";

/** Profil gardé du dernier lancement, pour afficher l'app sans attendre le serveur. */
function cachedUser(): User | null {
  if (!getToken()) return null;
  try {
    return JSON.parse(localStorage.getItem(USER) ?? "null");
  } catch {
    return null;
  }
}

/** Garde (ou efface) le profil pour le prochain lancement. */
function keepUser(u: User | null) {
  if (u) localStorage.setItem(USER, JSON.stringify(u));
  else localStorage.removeItem(USER);
}

export function AuthProvider({ children }: { children: ReactNode }) {
  const [user, setUserState] = useState<User | null>(cachedUser);
  const [loading, setLoading] = useState(() => !!getToken() && !cachedUser());

  const setUser = (u: User | null) => {
    keepUser(u);
    setUserState(u);
  };

  const refresh = async () => {
    try {
      setUser(await api<User>("/me"));
    } catch (err) {
      // Hors ligne ou serveur lent : on garde la session ; seul un refus la ferme.
      if (err instanceof ApiError && err.status === 401) {
        setToken(null);
        setUser(null);
      }
    }
  };

  useEffect(() => {
    if (getToken()) void refresh().finally(() => setLoading(false));
  }, []);

  /** Ouvre la session ; un compte élève est refusé sans rien garder. */
  const enter = (r: { token: string; user: User }) => {
    if (r.user.role !== "teacher") throw new Error(MSG_ELEVE);
    setToken(r.token);
    setUser(r.user);
    return r.user;
  };

  return (
    <AuthCtx.Provider
      value={{
        user,
        loading,
        refresh,
        login: async (email, password, confirmToken) =>
          enter(await post("/auth/login", { email, password, ...(confirmToken ? { confirm_token: confirmToken } : {}) })),
        register: async (b) => {
          const r = await post("/auth/register", b);
          return r.pending ? null : enter(r);
        },
        logout: () => {
          setToken(null);
          setUser(null);
        },
      }}
    >
      {children}
    </AuthCtx.Provider>
  );
}
