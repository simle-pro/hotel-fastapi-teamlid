import dayjs from "dayjs";
import "dayjs/locale/ru";
import { getLang, t } from "@/lib/i18n";

dayjs.locale("ru");

const CURRENCY: Record<string, string> = { USD: "$", EUR: "€", RUB: "₽", TJS: "сом." };

export function money(value: number | string | null | undefined, currency?: string | null) {
  const num = Number(value ?? 0);
  const text = num.toLocaleString(getLang() === "en" ? "en-US" : "ru-RU", {
    minimumFractionDigits: Number.isInteger(num) ? 0 : 2,
    maximumFractionDigits: 2,
  });
  const sign = currency ? t(CURRENCY[currency] ?? currency) : "";
  return sign ? `${text} ${sign}` : text;
}

/** Форма слова для числа n. Английский: 1 — one, иначе many; таджикский после числа — one. */
export function plural(n: number, one: string, few: string, many: string) {
  const lang = getLang();
  if (lang === "en") return t(n === 1 ? one : many);
  if (lang === "tg") return t(one);
  const m10 = n % 10;
  const m100 = n % 100;
  if (m10 === 1 && m100 !== 11) return one;
  if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return few;
  return many;
}

export const nightsLabel = (n: number) => `${n} ${plural(n, t("ночь"), t("ночи"), t("ночей"))}`;

export const isoDate = (d: Date | string | null | undefined) =>
  d ? dayjs(d).format("YYYY-MM-DD") : undefined;

export const humanDate = (d: string) => dayjs(d).locale(getLang()).format(getLang() === "en" ? "MMMM D" : "D MMMM");
export const humanDateYear = (d: string) =>
  dayjs(d).locale(getLang()).format(getLang() === "en" ? "MMMM D, YYYY" : "D MMMM YYYY");

export function nightsBetween(checkIn?: string | null, checkOut?: string | null) {
  if (!checkIn || !checkOut) return 0;
  return Math.max(0, dayjs(checkOut).diff(dayjs(checkIn), "day"));
}

export const ROOM_TYPES: Record<string, string> = {
  standard: "Стандарт",
  deluxe: "Делюкс",
  suite: "Люкс",
  family: "Семейный",
  single: "Одноместный",
  double: "Двухместный",
};

export const roomTypeLabel = (type: string | null | undefined) =>
  type ? t(ROOM_TYPES[type.toLowerCase()] ?? type[0].toUpperCase() + type.slice(1)) : t("Номер");

/** Детерминированная «обложка» отеля: в API нет фотографий, поэтому рисуем градиент. */
const GRADIENTS = [
  ["#FFE14D", "#FF9F43"],
  ["#7BD3EA", "#4A90E2"],
  ["#A1EEBD", "#3FB984"],
  ["#FFB4C2", "#E85D75"],
  ["#C3B1E1", "#7B61FF"],
  ["#FFD6A5", "#FF7F50"],
  ["#B5E8FF", "#2EC4B6"],
];

export function coverGradient(seed: number) {
  const [a, b] = GRADIENTS[Math.abs(seed) % GRADIENTS.length];
  return `linear-gradient(135deg, ${a} 0%, ${b} 100%)`;
}
