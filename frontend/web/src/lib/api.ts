import axios from "axios";

// Типы по контрактам из ТЗ (раздел 4) и docs/api-contracts.md.

export type Role = "guest" | "admin";

export interface User {
  id: number;
  email: string;
  first_name: string | null;
  last_name: string | null;
  phone: string | null;
  role: Role;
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
  rating: string | number;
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
}

export interface SearchParams {
  city?: string;
  check_in?: string;
  check_out?: string;
  min_price?: number;
  max_price?: number;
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
function refreshTokens(): Promise<boolean> {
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

// ---------- Методы по сервисам ----------

export const UserApi = {
  register: (data: {
    email: string;
    password: string;
    first_name?: string;
    last_name?: string;
    phone?: string;
  }) => api<User>("user", "/register", { method: "POST", body: data, auth: false }),
  login: (email: string, password: string) =>
    api<TokenPair>("user", "/login", { method: "POST", body: { email, password }, auth: false }),
  me: () => api<User>("user", "/users/me"),
  update: (id: number, data: Partial<Pick<User, "first_name" | "last_name" | "phone">>) =>
    api<User>("user", `/users/${id}`, { method: "PUT", body: data }),
};

export const HotelApi = {
  search: (params: SearchParams) =>
    api<Room[]>("hotel", "/hotels", { query: { ...params }, auth: false }),
  hotel: (id: number) => api<Hotel>("hotel", `/hotels/${id}`, { auth: false }),
  rooms: (hotelId: number) => api<Room[]>("hotel", `/hotels/${hotelId}/rooms`, { auth: false }),
  room: (id: number, check_in?: string, check_out?: string) =>
    api<Room>("hotel", `/rooms/${id}`, { query: { check_in, check_out }, auth: false }),
  createHotel: (data: Omit<Hotel, "id">) =>
    api<Hotel>("hotel", "/hotels", { method: "POST", body: data }),
  createRoom: (
    hotelId: number,
    data: {
      room_type: string;
      price_per_night: number;
      currency: string;
      total_rooms: number;
      available_rooms: number;
    },
  ) => api<Room>("hotel", `/hotels/${hotelId}/rooms`, { method: "POST", body: data }),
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
  cancel: (id: number) => api<Booking>("booking", `/bookings/${id}`, { method: "DELETE" }),
};

export function errorMessage(error: unknown): string {
  if (error instanceof ApiError) return error.message;
  if (error instanceof Error) return error.message;
  return "Что-то пошло не так";
}
