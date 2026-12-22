"use client";

import { useQuery, useQueryClient } from "@tanstack/react-query";
import { createContext, useCallback, useContext, useEffect, useSyncExternalStore, type ReactNode } from "react";

import { refreshTokens, tokenStore, UserApi, type User } from "./api";
import { t } from "@/lib/i18n";

interface AuthState {
  user: User | null;
  isAuthenticated: boolean;
  isLoading: boolean;
  login: (email: string, password: string) => Promise<User>;
  logout: () => void;
}

const AuthContext = createContext<AuthState | null>(null);

function subscribe(callback: () => void) {
  window.addEventListener("hb-auth", callback);
  window.addEventListener("storage", callback);
  return () => {
    window.removeEventListener("hb-auth", callback);
    window.removeEventListener("storage", callback);
  };
}

const getToken = () => tokenStore.get()?.access_token ?? null;

/** Роль из payload access-токена (без проверки подписи — только чтобы заметить смену роли). */
function tokenRole(token: string | null): string | null {
  try {
    const part = token?.split(".")[1];
    if (!part) return null;
    const json = atob(part.replace(/-/g, "+").replace(/_/g, "/"));
    return (JSON.parse(json) as { role?: string }).role ?? null;
  } catch {
    return null;
  }
}

export function AuthProvider({ children }: { children: ReactNode }) {
  const queryClient = useQueryClient();
  const token = useSyncExternalStore(subscribe, getToken, () => null);

  const me = useQuery({
    queryKey: ["me", token],
    queryFn: UserApi.me,
    enabled: !!token,
    retry: false,
    staleTime: 60_000,
  });

  // Админ одобрил заявку → в профиле уже manager, а в токене ещё guest: берём новый токен.
  const profileRole = me.data?.role;
  useEffect(() => {
    if (token && profileRole && tokenRole(token) !== profileRole) void refreshTokens();
  }, [token, profileRole]);

  const login = useCallback(
    async (email: string, password: string) => {
      tokenStore.set(await UserApi.login(email, password));
      const user = await UserApi.me();
      queryClient.setQueryData(["me", getToken()], user);
      return user;
    },
    [queryClient],
  );

  const logout = useCallback(() => {
    tokenStore.set(null);
    queryClient.removeQueries({ queryKey: ["bookings"] });
    queryClient.removeQueries({ queryKey: ["me"] });
  }, [queryClient]);

  const user = token ? (me.data ?? null) : null;
  return (
    <AuthContext.Provider
      value={{
        user,
        isAuthenticated: !!user,
        isLoading: !!token && me.isPending,
        login,
        logout,
      }}
    >
      {children}
    </AuthContext.Provider>
  );
}

export function useAuth() {
  const ctx = useContext(AuthContext);
  if (!ctx) throw new Error(t("useAuth вне AuthProvider"));
  return ctx;
}
