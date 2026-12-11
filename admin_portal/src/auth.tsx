import { createContext, useContext, useEffect, useState, type ReactNode } from "react";
import { api, refreshSession, setTokens, storedRefresh } from "./api";

export interface User { full_name: string; role: string | null; role_name: string | null; permissions: string[]; must_change_password?: boolean; }
interface Auth {
  user: User | null;
  ready: boolean;
  login: (identifier: string, password: string) => Promise<void>;
  logout: () => Promise<void>;
  register: (body: Record<string, string>) => Promise<void>;
}

const Context = createContext<Auth>(null!);
export const useAuth = () => useContext(Context);

export function AuthProvider({ children }: { children: ReactNode }) {
  const [user, setUser] = useState<User | null>(null);
  const [ready, setReady] = useState(false);

  useEffect(() => {
    (async () => {
      try { if (await refreshSession()) setUser(await api<User>("/auth/me/")); }
      catch { /* server unreachable: show the login screen */ }
      finally { setReady(true); }
    })();
  }, []);

  async function login(identifier: string, password: string) {
    const data = await api<{ access: string; refresh: string; user: User }>("/auth/login/", { identifier, password });
    setTokens(data);
    setUser(data.user);
  }

  async function register(body: Record<string, string>) {
    const data = await api<{ access: string; refresh: string; user: User }>("/auth/register/", body);
    setTokens(data);
    setUser(data.user);
  }

  async function logout() {
    const refresh = storedRefresh();
    try { if (refresh) await api("/auth/logout/", { refresh }); }
    finally { setTokens(null); setUser(null); }
  }

  return <Context.Provider value={{ user, ready, login, logout, register }}>{children}</Context.Provider>;
}
