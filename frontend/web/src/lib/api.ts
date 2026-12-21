import axios from "axios";

// Типы по контрактам из ТЗ (раздел 4) и docs/api-contracts.md.

export type Role = "guest" | "manager" | "admin";

/** Заявка на роль менеджера (продавца отелей): её принимает или отклоняет администратор. */
export type ManagerStatus = "pending" | "approved" | "rejected";

export interface User {
  id: number;
  email: string;
  first_name: string | null;
  last_name: string | null;
  phone: string | null;
  role: Role;
  /** Есть в /users/me, /register и в заявках; null — заявки не было. */
  manager_status?: ManagerStatus | null;
  /** Подтверждён ли email кодом из письма (есть в /users/me и /register). */
  email_verified?: boolean;
  /** Аватар, загруженный с диска (/avatars/<файл>); показывать через mediaUrl(). */
  avatar_url?: string | null;
}

export interface TokenPair {
  access_token: string;
  refresh_token: string;
  token_type: "bearer";
}

/** Контракт 4.2: строка поиска — категория номеров конкретного отеля. */
export interface Room {
  id: number;
  hotel_id: number;
  hotel_name: string;
  city: string;
  room_type: string;
  price_per_night: number;
  currency: string;
  available_rooms: number;
}

export interface Hotel {
  id: number;
  name: string;
  city: string;
  country: string;
  address: string;
  description: string;
  /** Средняя оценка гостей (0 — отзывов ещё нет). */
  rating: number;
  reviews_count: number;
  /** id менеджера-владельца. */
  owner_id: number | null;
  /** Коды удобств (подписи — в lib/amenities.ts). */
  amenities?: string[];
  /** Ссылки на фото, первая — обложка. */
  photos?: string[];
}

export type HotelInput = Pick<Hotel, "name" | "city" | "country" | "address" | "description"> & {
  amenities?: string[];
  photos?: string[];
};

/** Номер для управления: вместимость и сколько из неё сдаётся. */
export interface RoomAdmin {
  id: number;
  room_type: string;
  price_per_night: number;
  currency: string;
  total_rooms: number;
  available_rooms: number;
}

export type RoomInput = Omit<RoomAdmin, "id">;

/** Отель в разделе «Мои отели» — вместе с номерами. */
export interface MyHotel extends Hotel {
  rooms: RoomAdmin[];
}

export interface Review {
  id: number;
  hotel_id: number;
  user_id: number;
  author: string;
  rating: number;
  comment: string;
  created_at: string;
  updated_at: string;
  /** Ответ владельца отеля или администратора. */
  reply?: string | null;
  reply_at?: string | null;
}

export type BookingStatus = "pending" | "confirmed" | "cancelled";

/** Контракт 4.3 + дополнительные поля Booking Service. */
export interface Booking {
  id: number;
  user_id: number;
  room_id: number;
  check_in: string;
  check_out: string;
  nights: number;
  total_price: number;
  status: BookingStatus;
  created_at: string;
  hotel_id: number | null;
  hotel_name: string | null;
  room_type: string | null;
  price_per_night: number | null;
  currency: string | null;
  /** Когда и почему отменена (null, пока бронь активна). */
  cancelled_at?: string | null;
  cancel_reason?: string | null;
  /** Последний день бесплатной отмены и можно ли отменить сейчас (считает Booking Service). */
  cancel_until?: string;
  can_cancel?: boolean;
  rescheduled_at?: string | null;
}

export interface BookingStats {
  total: number;
  confirmed: number;
  cancelled: number;
  pending: number;
  upcoming: number;
  nights: number;
  cancel_rate: number;
  revenue: { currency: string; amount: number }[];
  top_hotels: { hotel_id: number | null; hotel_name: string | null; bookings: number; nights: number }[];
  last_30_days: { day: string; bookings: number; cancelled: number }[];
  cancel_reasons: { reason: string; count: number }[];
}

export type SortOrder = "default" | "price_asc" | "price_desc" | "rating_desc";

export interface SearchParams {
  city?: string;
  check_in?: string;
  check_out?: string;
  min_price?: number;
  max_price?: number;
  /** Удобства через запятую: нужны все, например "wifi,pool". */
  amenities?: string;
  sort?: SortOrder;
  page?: number;
  page_size?: number;
}

/** Ошибка в едином формате (ТЗ, раздел 3.6). */
export class ApiError extends Error {
  constructor(
    public code: string,
    message: string,
    public status: number,
  ) {
    super(message);
  }
}

type Service = "user" | "hotel" | "booking";

const TOKENS_KEY = "hb.tokens";

export const tokenStore = {
  get(): TokenPair | null {
    if (typeof window === "undefined") return null;
    try {
      return JSON.parse(localStorage.getItem(TOKENS_KEY) ?? "null");
    } catch {
      return null;
    }
  },
  set(tokens: TokenPair | null) {
    if (tokens) localStorage.setItem(TOKENS_KEY, JSON.stringify(tokens));
    else localStorage.removeItem(TOKENS_KEY);
    window.dispatchEvent(new Event("hb-auth"));
  },
};

/**
 * Axios-клиент. Браузер ходит в Next.js (`NEXT_PUBLIC_API_URL`, по умолчанию `/api`),
 * а сервер Next.js проксирует запрос в нужный микросервис (адреса — в `.env`).
 */
export const http = axios.create({
  baseURL: process.env.NEXT_PUBLIC_API_URL || "/api",
  timeout: Number(process.env.NEXT_PUBLIC_API_TIMEOUT_MS) || 30_000,
  headers: { Accept: "application/json" },
});

declare module "axios" {
  interface AxiosRequestConfig {
    /** Не подставлять Bearer-токен (логин, регистрация, публичный поиск). */
    skipAuth?: boolean;
    /** Запрос уже повторён после обновления токена. */
    _retried?: boolean;
  }
}

/** Ошибку axios → ApiError единого формата. */
function toApiError(error: unknown): ApiError {
  if (error instanceof ApiError) return error;
  if (!axios.isAxiosError(error)) return new ApiError("UNKNOWN_ERROR", "Что-то пошло не так", 0);
  const response = error.response;
  if (!response) {
    return error.code === "ECONNABORTED" || error.code === "ETIMEDOUT"
      ? new ApiError("NETWORK_ERROR", "Сервер не отвечает. Попробуйте ещё раз", 0)
      : new ApiError("NETWORK_ERROR", "Нет соединения с сервером", 0);
  }
  const err = (response.data as { error?: { code?: string; message?: string; status?: number } })?.error;
  return new ApiError(
    err?.code ?? "HTTP_ERROR",
    err?.message ?? `Ошибка ${response.status}`,
    err?.status ?? response.status,
  );
}

let refreshing: Promise<boolean> | null = null;

/** POST /refresh: одна попытка на все параллельные запросы. */
export function refreshTokens(): Promise<boolean> {
  const tokens = tokenStore.get();
  if (!tokens) return Promise.resolve(false);
  refreshing ??= http
    .post<TokenPair>("/user/refresh", { refresh_token: tokens.refresh_token }, { skipAuth: true })
    .then((r) => {
      tokenStore.set(r.data);
      return true;
    })
    .catch(() => {
      tokenStore.set(null);
      return false;
    })
    .finally(() => {
      refreshing = null;
    });
  return refreshing;
}

// Подставляем access-токен в каждый запрос.
http.interceptors.request.use((config) => {
  const tokens = tokenStore.get();
  if (!config.skipAuth && tokens) config.headers.set("Authorization", `Bearer ${tokens.access_token}`);
  return config;
});

// Любой сервис может ответить TOKEN_EXPIRED — обновляем пару токенов и повторяем один раз.
http.interceptors.response.use(undefined, async (error) => {
  const config = axios.isAxiosError(error) ? error.config : undefined;
  const code = axios.isAxiosError(error) ? (error.response?.data as { error?: { code?: string } })?.error?.code : undefined;
  if (config && !config.skipAuth && !config._retried && code === "TOKEN_EXPIRED" && (await refreshTokens())) {
    config._retried = true;
    return http.request(config);
  }
  throw toApiError(error);
});

interface RequestOptions {
  method?: string;
  body?: unknown;
  query?: Record<string, string | number | undefined | null>;
  headers?: Record<string, string>;
  auth?: boolean;
}

export async function api<T>(service: Service, path: string, opts: RequestOptions = {}): Promise<T> {
  const params = Object.fromEntries(
    Object.entries(opts.query ?? {}).filter(([, v]) => v !== undefined && v !== null && v !== ""),
  );
  try {
    const response = await http.request<T>({
      url: `/${service}${path}`,
      method: opts.method ?? "GET",
      params,
      data: opts.body,
      headers: opts.headers,
      skipAuth: opts.auth === false,
    });
    return response.status === 204 ? (undefined as T) : response.data;
  } catch (error) {
    throw toApiError(error);
  }
}

/**
 * Ссылка для <img>: файлы, загруженные с диска, лежат в сервисах (/media/… — Hotel Service,
 * /avatars/… — User Service) и открываются через тот же прокси /api. Внешние ссылки — как есть.
 */
export function mediaUrl(url: string | null | undefined): string | undefined {
  if (!url) return undefined;
  const base = (process.env.NEXT_PUBLIC_API_URL || "/api").replace(/\/$/, "");
  if (url.startsWith("/media/")) return `${base}/hotel${url}`;
  if (url.startsWith("/avatars/")) return `${base}/user${url}`;
  return url;
}

// ---------- Методы по сервисам ----------

export const UserApi = {
  register: (data: {
    email: string;
    password: string;
    first_name?: string;
    last_name?: string;
    phone?: string;
    /** Галочка «Я менеджер»: создаётся заявка, админу приходит уведомление. */
    as_manager?: boolean;
  }) => api<User>("user", "/register", { method: "POST", body: data, auth: false }),
  login: (email: string, password: string) =>
    api<TokenPair>("user", "/login", { method: "POST", body: { email, password }, auth: false }),
  me: () => api<User>("user", "/users/me"),
  update: (id: number, data: Partial<Pick<User, "first_name" | "last_name" | "phone">>) =>
    api<User>("user", `/users/${id}`, { method: "PUT", body: data }),
  requestManager: () => api<User>("user", "/users/me/manager-request", { method: "POST" }),
  managerRequests: (status: ManagerStatus | "all" = "pending") =>
    api<User[]>("user", "/manager-requests", { query: { status } }),
  approveManager: (userId: number) =>
    api<User>("user", `/manager-requests/${userId}/approve`, { method: "POST" }),
  rejectManager: (userId: number) =>
    api<User>("user", `/manager-requests/${userId}/reject`, { method: "POST" }),
  sendVerification: () => api<{ message: string }>("user", "/users/me/verify-email/send", { method: "POST" }),
  verifyEmail: (code: string) => api<User>("user", "/users/me/verify-email", { method: "POST", body: { code } }),
  forgotPassword: (email: string) =>
    api<{ message: string }>("user", "/password/forgot", { method: "POST", body: { email }, auth: false }),
  resetPassword: (email: string, code: string, new_password: string) =>
    api<{ message: string }>("user", "/password/reset", {
      method: "POST",
      body: { email, code, new_password },
      auth: false,
    }),
  changePassword: (current_password: string, new_password: string) =>
    api<{ message: string }>("user", "/users/me/password", {
      method: "POST",
      body: { current_password, new_password },
    }),
  /** Аватар: тело запроса — сам файл (JPEG после редактора). */
  uploadAvatar: (file: Blob) =>
    api<User>("user", "/users/me/avatar", { method: "PUT", body: file, headers: { "Content-Type": file.type || "image/jpeg" } }),
  deleteAvatar: () => api<User>("user", "/users/me/avatar", { method: "DELETE" }),
  deleteAccount: (password: string) => api<void>("user", "/users/me/delete", { method: "POST", body: { password } }),
};

export const HotelApi = {
  search: (params: SearchParams) =>
    api<Room[]>("hotel", "/hotels", { query: { ...params }, auth: false }),
  hotel: (id: number) => api<Hotel>("hotel", `/hotels/${id}`, { auth: false }),
  rooms: (hotelId: number) => api<Room[]>("hotel", `/hotels/${hotelId}/rooms`, { auth: false }),
  room: (id: number, check_in?: string, check_out?: string) =>
    api<Room>("hotel", `/rooms/${id}`, { query: { check_in, check_out }, auth: false }),
  /** Менеджеру — его отели, администратору — все (с номерами). */
  myHotels: () => api<MyHotel[]>("hotel", "/hotels/mine"),
  createHotel: (data: HotelInput) => api<Hotel>("hotel", "/hotels", { method: "POST", body: data }),
  updateHotel: (id: number, data: HotelInput) =>
    api<Hotel>("hotel", `/hotels/${id}`, { method: "PUT", body: data }),
  /** Фото отеля с диска → ссылка /media/<файл> для поля photos. */
  uploadPhoto: (file: Blob) =>
    api<{ url: string }>("hotel", "/uploads", {
      method: "POST",
      body: file,
      headers: { "Content-Type": file.type || "image/jpeg" },
    }),
  deleteHotel: (id: number) => api<void>("hotel", `/hotels/${id}`, { method: "DELETE" }),
  createRoom: (hotelId: number, data: RoomInput) =>
    api<Room>("hotel", `/hotels/${hotelId}/rooms`, { method: "POST", body: data }),
  updateRoom: (id: number, data: RoomInput) =>
    api<Room>("hotel", `/rooms/${id}`, { method: "PUT", body: data }),
  deleteRoom: (id: number) => api<void>("hotel", `/rooms/${id}`, { method: "DELETE" }),
  reviews: (hotelId: number) => api<Review[]>("hotel", `/hotels/${hotelId}/reviews`, { auth: false }),
  /** Создать или изменить свой отзыв (только после брони в этом отеле). */
  saveReview: (hotelId: number, data: { rating: number; comment: string }) =>
    api<Review>("hotel", `/hotels/${hotelId}/reviews`, { method: "POST", body: data }),
  deleteReview: (id: number) => api<void>("hotel", `/reviews/${id}`, { method: "DELETE" }),
  /** Ответ владельца отеля (или администратора) на отзыв. */
  replyReview: (id: number, text: string) =>
    api<Review>("hotel", `/reviews/${id}/reply`, { method: "PUT", body: { text } }),
  deleteReply: (id: number) => api<Review>("hotel", `/reviews/${id}/reply`, { method: "DELETE" }),
  favorites: () => api<Hotel[]>("hotel", "/favorites"),
  addFavorite: (id: number) => api<void>("hotel", `/hotels/${id}/favorite`, { method: "PUT" }),
  removeFavorite: (id: number) => api<void>("hotel", `/hotels/${id}/favorite`, { method: "DELETE" }),
};

export const BookingApi = {
  create: (data: { room_id: number; check_in: string; check_out: string }, idempotencyKey: string) =>
    api<Booking>("booking", "/bookings", {
      method: "POST",
      body: data,
      headers: { "Idempotency-Key": idempotencyKey },
    }),
  list: () => api<Booking[]>("booking", "/bookings"),
  get: (id: number) => api<Booking>("booking", `/bookings/${id}`),
  cancel: (id: number, reason?: string | null) =>
    api<Booking>("booking", `/bookings/${id}/cancel`, { method: "POST", body: { reason: reason || null } }),
  reschedule: (id: number, check_in: string, check_out: string) =>
    api<Booking>("booking", `/bookings/${id}/reschedule`, { method: "POST", body: { check_in, check_out } }),
  stats: () => api<BookingStats>("booking", "/bookings/stats"),
  /** PDF-ваучер: скачивается с токеном и открывается в новой вкладке. */
  openVoucher: async (id: number) => {
    // Окно открываем сразу (по клику), иначе браузер посчитает его всплывающим.
    const win = window.open("", "_blank");
    try {
      const response = await http.get<Blob>(`/booking/bookings/${id}/voucher.pdf`, { responseType: "blob" });
      const url = URL.createObjectURL(response.data);
      if (win) win.location.href = url;
      else window.location.href = url;
      setTimeout(() => URL.revokeObjectURL(url), 60_000);
    } catch (error) {
      win?.close();
      throw error;
    }
  },
};

export function errorMessage(error: unknown): string {
  if (error instanceof ApiError) return error.message;
  if (error instanceof Error) return error.message;
  return "Что-то пошло не так";
}
