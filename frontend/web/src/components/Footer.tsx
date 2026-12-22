"use client";

import Link from "next/link";

import { useAuth } from "@/lib/auth";
import { t } from "@/lib/i18n";

import { LanguageSwitch } from "./LanguageSwitch";

const API_LINKS = [
  { href: "http://localhost:8001/docs", label: "User API" },
  { href: "http://localhost:8002/docs", label: "Hotel API" },
  { href: "http://localhost:8003/docs", label: "Booking API" },
];

/** Футер в стиле веб-версии Instagram: строка мелких серых ссылок и копирайт по центру. */
export function Footer() {
  const { isAuthenticated } = useAuth();
  // Вошли — ссылки на профиль и брони; нет — на вход и регистрацию.
  const LINKS = [
    { href: "/", label: t("Отели") },
    ...(isAuthenticated
      ? [
          { href: "/bookings", label: t("Мои брони") },
          { href: "/profile", label: t("Профиль") },
        ]
      : [
          { href: "/login", label: t("Вход") },
          { href: "/register", label: t("Регистрация") },
        ]),
    { href: "/how-it-works", label: t("Как это работает") },
    { href: "/download", label: t("Скачать приложение") },
    ...API_LINKS,
  ];
  return (
    <footer className="ig-footer">
      <nav className="ig-footer__links" aria-label={t("Ссылки в подвале")}>
        {LINKS.map((l) =>
          l.href.startsWith("http") ? (
            <a key={l.href} href={l.href} target="_blank" rel="noreferrer">
              {l.label}
            </a>
          ) : (
            <Link key={l.href} href={l.href}>
              {l.label}
            </Link>
          ),
        )}
      </nav>
      <div className="ig-footer__meta">
        <LanguageSwitch compact />
        <span>{t("© 2026 Отели · система бронирования на FastAPI")}</span>
      </div>
    </footer>
  );
}
