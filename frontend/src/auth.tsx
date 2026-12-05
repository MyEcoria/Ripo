import { createContext, useContext, useEffect, useState, type ReactNode } from "react";
import { api, getToken, post, setToken, type User } from "./api";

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
  login: (email: string, password: string) => Promise<User>;
  register: (b: RegisterInput) => Promise<User>;
  logout: () => void;
  refresh: () => Promise<void>;
}

const AuthCtx = createContext<Ctx>(null as unknown as Ctx);
export const useAuth = () => useContext(AuthCtx);

export function AuthProvider({ children }: { children: ReactNode }) {
  const [user, setUser] = useState<User | null>(null);
  const [loading, setLoading] = useState(!!getToken());

  const refresh = async () => {
    try {
      setUser(await api<User>("/me"));
    } catch {
      setToken(null);
      setUser(null);
    }
  };

  useEffect(() => {
    if (getToken()) refresh().finally(() => setLoading(false));
  }, []);

  const enter = (r: { token: string; user: User }) => {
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
        login: async (email, password) => enter(await post("/auth/login", { email, password })),
        register: async (b) => enter(await post("/auth/register", b)),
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
