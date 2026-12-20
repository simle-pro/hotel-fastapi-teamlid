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

async function parse<T>(response: Response): Promise<T> {
  if (response.status === 204) return undefined as T;
  const body = await response.json().catch(() => null);
  if (!response.ok) {
    const err = body?.error;
    throw new ApiError(
      err?.code ?? "HTTP_ERROR",
      err?.message ?? `Ошибка ${response.status}`,
      err?.status ?? response.status,
    );
  }
  return body as T;
}

let refreshing: Promise<boolean> | null = null;

/** POST /refresh: одна попытка на все параллельные запросы. */
async function refreshTokens(): Promise<boolean> {
  const tokens = tokenStore.get();
  if (!tokens) return false;
  refreshing ??= fetch("/api/user/refresh", {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ refresh_token: tokens.refresh_token }),
  })
    .then(async (r) => {
      if (!r.ok) {
        tokenStore.set(null);
        return false;
      }
      tokenStore.set(await r.json());
      return true;
    })
    .catch(() => false)
    .finally(() => {
      refreshing = null;
    });
  return refreshing;
}

interface RequestOptions {
  method?: string;
  body?: unknown;
  query?: Record<string, string | number | undefined | null>;
  headers?: Record<string, string>;
  auth?: boolean;
}

export async function api<T>(service: Service, path: string, opts: RequestOptions = {}): Promise<T> {
  const url = new URL(`/api/${service}${path}`, window.location.origin);
  for (const [k, v] of Object.entries(opts.query ?? {})) {
    if (v !== undefined && v !== null && v !== "") url.searchParams.set(k, String(v));
  }

  const send = () => {
    const headers: Record<string, string> = { ...opts.headers };
    if (opts.body !== undefined) headers["Content-Type"] = "application/json";
    const tokens = tokenStore.get();
    if (opts.auth !== false && tokens) headers.Authorization = `Bearer ${tokens.access_token}`;
    return fetch(url, {
      method: opts.method ?? "GET",
      headers,
      body: opts.body !== undefined ? JSON.stringify(opts.body) : undefined,
    });
  };

  let response = await send();
  // Любой сервис может ответить TOKEN_EXPIRED — обновляем пару токенов и повторяем один раз.
  if (response.status === 401 && opts.auth !== false && tokenStore.get()) {
    const body = await response.clone().json().catch(() => null);
    if (body?.error?.code === "TOKEN_EXPIRED" && (await refreshTokens())) {
      response = await send();
    }
  }
  return parse<T>(response);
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
