"use client";

import { useQuery, useQueryClient } from "@tanstack/react-query";
import { createContext, useCallback, useContext, useSyncExternalStore, type ReactNode } from "react";

import { tokenStore, UserApi, type User } from "./api";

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
  if (!ctx) throw new Error("useAuth вне AuthProvider");
  return ctx;
}
