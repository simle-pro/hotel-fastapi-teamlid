"use client";

import { MantineProvider } from "@mantine/core";
import { DatesProvider } from "@mantine/dates";
import { Notifications } from "@mantine/notifications";
import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import type { ReactNode } from "react";

import { ApiError } from "@/lib/api";
import { AuthProvider } from "@/lib/auth";
import { I18nProvider, useLang } from "@/lib/i18n";
import { ChatSocketProvider } from "@/lib/chat";
import { theme } from "@/lib/theme";

let browserQueryClient: QueryClient | undefined;

function makeQueryClient() {
  return new QueryClient({
    defaultOptions: {
      queries: {
        staleTime: 30_000,
        refetchOnWindowFocus: false,
        // Ошибки 4xx повторять бессмысленно, 503 — можно ещё раз.
        retry: (count, error) => !(error instanceof ApiError && error.status < 500) && count < 2,
      },
    },
  });
}

function getQueryClient() {
  if (typeof window === "undefined") return makeQueryClient();
  browserQueryClient ??= makeQueryClient();
  return browserQueryClient;
}

/** Календарь Mantine на текущем языке сайта. */
function LocalizedDates({ children }: { children: ReactNode }) {
  const { lang } = useLang();
  return <DatesProvider settings={{ locale: lang, firstDayOfWeek: 1 }}>{children}</DatesProvider>;
}

export function Providers({ children }: { children: ReactNode }) {
  return (
    <QueryClientProvider client={getQueryClient()}>
      <MantineProvider theme={theme} defaultColorScheme="auto">
        <I18nProvider>
        <LocalizedDates>
          <Notifications position="top-center" />
          <AuthProvider>
            <ChatSocketProvider>{children}</ChatSocketProvider>
          </AuthProvider>
        </LocalizedDates>
        </I18nProvider>
      </MantineProvider>
    </QueryClientProvider>
  );
}
