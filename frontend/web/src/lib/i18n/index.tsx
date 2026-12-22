"use client";

import dayjs from "dayjs";
import "dayjs/locale/en";
import "dayjs/locale/ru";
import "dayjs/locale/tg";
import { createContext, Fragment, useCallback, useContext, useEffect, useState, type ReactNode } from "react";

import en from "./en.json";
import tg from "./tg.json";

/** Языки сайта: русский (основной, он же ключ перевода), таджикский и английский. */
export type Lang = "ru" | "tg" | "en";

export const LANGS: { code: Lang; label: string; short: string }[] = [
  { code: "ru", label: "Русский", short: "RU" },
  { code: "tg", label: "Тоҷикӣ", short: "TJ" },
  { code: "en", label: "English", short: "EN" },
];

const DICTS: Record<Lang, Record<string, string>> = { ru: {}, en, tg };
const STORAGE_KEY = "hb.lang";

let current: Lang = "ru";

export const getLang = () => current;

/**
 * Перевод строки. Ключ — русский текст; {0}, {1} — подстановки.
 * Нет перевода — показываем русский, чтобы сайт никогда не показывал пустоту.
 */
export function t(key: string, ...args: unknown[]): string {
  const text = DICTS[current][key] ?? key;
  return args.length ? text.replace(/\{(\d+)\}/g, (m, i) => (args[+i] === undefined ? m : String(args[+i]))) : text;
}

function apply(lang: Lang) {
  current = lang;
  dayjs.locale(lang);
  if (typeof document !== "undefined") document.documentElement.lang = lang;
}

function stored(): Lang {
  if (typeof window === "undefined") return "ru";
  const v = window.localStorage.getItem(STORAGE_KEY);
  return v === "en" || v === "tg" ? v : "ru";
}

const LangContext = createContext<{ lang: Lang; setLang: (lang: Lang) => void }>({
  lang: "ru",
  setLang: () => {},
});

/**
 * Язык выбирается на клиенте: сервер всегда отдаёт русскую страницу, после загрузки
 * подставляется сохранённый язык. Смена языка пересоздаёт дерево (key), чтобы все t() пересчитались.
 */
export function I18nProvider({ children }: { children: ReactNode }) {
  const [lang, setLangState] = useState<Lang>("ru");

  useEffect(() => {
    const saved = stored();
    apply(saved);
    // Сохранённый язык известен только в браузере — переключаемся сразу после загрузки.
    // eslint-disable-next-line react-hooks/set-state-in-effect
    if (saved !== "ru") setLangState(saved);
  }, []);

  const setLang = useCallback((next: Lang) => {
    window.localStorage.setItem(STORAGE_KEY, next);
    apply(next);
    setLangState(next);
  }, []);

  return (
    <LangContext.Provider value={{ lang, setLang }}>
      <Fragment key={lang}>{children}</Fragment>
    </LangContext.Provider>
  );
}

export const useLang = () => useContext(LangContext);
