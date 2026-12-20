import dayjs from "dayjs";
import "dayjs/locale/ru";

dayjs.locale("ru");

const CURRENCY: Record<string, string> = { USD: "$", EUR: "€", RUB: "₽", TJS: "сом." };

export function money(value: number | string | null | undefined, currency?: string | null) {
  const num = Number(value ?? 0);
  const text = num.toLocaleString("ru-RU", {
    minimumFractionDigits: Number.isInteger(num) ? 0 : 2,
    maximumFractionDigits: 2,
  });
  const sign = currency ? (CURRENCY[currency] ?? currency) : "";
  return sign ? `${text} ${sign}` : text;
}

export function plural(n: number, one: string, few: string, many: string) {
  const m10 = n % 10;
  const m100 = n % 100;
  if (m10 === 1 && m100 !== 11) return one;
  if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return few;
  return many;
}

export const nightsLabel = (n: number) => `${n} ${plural(n, "ночь", "ночи", "ночей")}`;

export const isoDate = (d: Date | string | null | undefined) =>
  d ? dayjs(d).format("YYYY-MM-DD") : undefined;

export const humanDate = (d: string) => dayjs(d).format("D MMMM");
export const humanDateYear = (d: string) => dayjs(d).format("D MMMM YYYY");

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

export const roomTypeLabel = (t: string | null | undefined) =>
  t ? (ROOM_TYPES[t.toLowerCase()] ?? t[0].toUpperCase() + t.slice(1)) : "Номер";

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
