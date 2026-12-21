import axios from "axios";
import type { NextRequest } from "next/server";

/**
 * Прокси браузер → микросервисы: /api/user/login → USER_SERVICE_URL/login и т.д.
 * Отдельного API Gateway в проекте нет (ТЗ, раздел 2.1), это лишь BFF-слой сайта:
 * сервисы сами проверяют JWT, прокси только пересылает запрос как есть.
 * Адреса сервисов задаются в .env (USER_SERVICE_URL, HOTEL_SERVICE_URL, BOOKING_SERVICE_URL).
 */
const SERVICES: Record<string, string | undefined> = {
  user: process.env.USER_SERVICE_URL ?? "http://localhost:8001",
  hotel: process.env.HOTEL_SERVICE_URL ?? "http://localhost:8002",
  booking: process.env.BOOKING_SERVICE_URL ?? "http://localhost:8003",
};

const NAMES: Record<string, string> = { user: "User", hotel: "Hotel", booking: "Booking" };

/** Axios для запросов сервер Next.js → микросервисы. Ответы любого статуса отдаём браузеру как есть. */
const backend = axios.create({
  timeout: Number(process.env.BACKEND_TIMEOUT_MS) || 30_000,
  responseType: "arraybuffer",
  validateStatus: () => true,
  maxRedirects: 0,
});

const FORWARD_HEADERS = ["authorization", "content-type", "accept", "idempotency-key"];

function errorResponse(status: number, code: string, message: string) {
  return Response.json({ error: { code, message, status } }, { status });
}

async function proxy(request: NextRequest, ctx: RouteContext<"/api/[service]/[...path]">) {
  const { service, path } = await ctx.params;
  const base = SERVICES[service];
  if (!base) return errorResponse(404, "NOT_FOUND", "Неизвестный сервис");

  const headers: Record<string, string> = {};
  for (const name of FORWARD_HEADERS) {
    const value = request.headers.get(name);
    if (value) headers[name] = value;
  }

  const hasBody = !["GET", "HEAD"].includes(request.method);
  try {
    const upstream = await backend.request<ArrayBuffer>({
      url: `${base.replace(/\/$/, "")}/${path.map(encodeURIComponent).join("/")}${request.nextUrl.search}`,
      method: request.method,
      headers,
      data: hasBody ? Buffer.from(await request.arrayBuffer()) : undefined,
    });
    const responseHeaders = new Headers();
    const contentType = upstream.headers["content-type"];
    if (typeof contentType === "string") responseHeaders.set("content-type", contentType);
    // Фото с диска (/media, /avatars) сервисы отдают с долгим кешем — передаём его браузеру.
    const cacheControl = upstream.headers["cache-control"];
    if (typeof cacheControl === "string") responseHeaders.set("cache-control", cacheControl);
    return new Response(upstream.status === 204 ? null : upstream.data, {
      status: upstream.status,
      headers: responseHeaders,
    });
  } catch {
    return errorResponse(
      503,
      `${service.toUpperCase()}_SERVICE_UNAVAILABLE`,
      `${NAMES[service]} Service временно недоступен`,
    );
  }
}

export { proxy as GET, proxy as POST, proxy as PUT, proxy as PATCH, proxy as DELETE };
