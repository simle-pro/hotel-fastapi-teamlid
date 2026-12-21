import "@mantine/core/styles.css";
import "@mantine/dates/styles.css";
import "@mantine/notifications/styles.css";
import "./globals.css";

import { ColorSchemeScript, mantineHtmlProps } from "@mantine/core";
import type { Metadata } from "next";
import localFont from "next/font/local";
import { Suspense } from "react";

import { Footer } from "@/components/Footer";
import { Header } from "@/components/Header";
import { TabBar } from "@/components/TabBar";

import { Providers } from "./providers";

// Onest (как в Яндексе) лежит в проекте: сборка не ходит в Google Fonts. Лицензия — fonts/Onest-OFL.txt.
const onest = localFont({
  src: "./fonts/Onest-Variable.ttf",
  weight: "100 900",
  style: "normal",
  display: "swap",
  variable: "--font-onest",
});

export const metadata: Metadata = {
  title: "Отели — поиск и бронирование",
  description: "Найдите отель по городу и датам и забронируйте номер за минуту",
};

export default function RootLayout({ children }: LayoutProps<"/">) {
  return (
    <html lang="ru" {...mantineHtmlProps} className={onest.variable}>
      <head>
        <ColorSchemeScript defaultColorScheme="auto" />
      </head>
      <body>
        <Providers>
          <Header />
          <main className="page">{children}</main>
          <Footer />
          {/* usePathname() — динамические данные, поэтому панель рендерится в Suspense. */}
          <Suspense fallback={null}>
            <TabBar />
          </Suspense>
        </Providers>
      </body>
    </html>
  );
}
