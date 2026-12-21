"use client";

import Link from "next/link";

import { useAuth } from "@/lib/auth";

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
    { href: "/", label: "Отели" },
    ...(isAuthenticated
      ? [
          { href: "/bookings", label: "Мои брони" },
          { href: "/profile", label: "Профиль" },
        ]
      : [
          { href: "/login", label: "Вход" },
          { href: "/register", label: "Регистрация" },
        ]),
    { href: "/how-it-works", label: "Как это работает" },
    { href: "/download", label: "Скачать приложение" },
    ...API_LINKS,
  ];
  return (
    <footer className="ig-footer">
      <nav className="ig-footer__links" aria-label="Ссылки в подвале">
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
        <span>Русский</span>
        <span>© 2026 Отели · система бронирования на FastAPI</span>
      </div>
    </footer>
  );
}
