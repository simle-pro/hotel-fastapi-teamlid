import "@mantine/core/styles.css";
import "@mantine/dates/styles.css";
import "@mantine/notifications/styles.css";
import "./globals.css";

import { ColorSchemeScript, mantineHtmlProps } from "@mantine/core";
import type { Metadata } from "next";
import { Onest } from "next/font/google";
import { Suspense } from "react";

import { Footer } from "@/components/Footer";
import { Header } from "@/components/Header";
import { TabBar } from "@/components/TabBar";

import { Providers } from "./providers";

const onest = Onest({ subsets: ["latin", "cyrillic"], variable: "--font-onest" });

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
