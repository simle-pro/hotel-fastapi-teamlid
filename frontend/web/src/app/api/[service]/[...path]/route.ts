import type { NextRequest } from "next/server";

/**
 * Прокси браузер → микросервисы: /api/user/login → USER_SERVICE_URL/login и т.д.
 * Отдельного API Gateway в проекте нет (ТЗ, раздел 2.1), это лишь BFF-слой сайта:
 * сервисы сами проверяют JWT, прокси только пересылает запрос как есть.
 */
const SERVICES: Record<string, string | undefined> = {
  user: process.env.USER_SERVICE_URL ?? "http://localhost:8001",
  hotel: process.env.HOTEL_SERVICE_URL ?? "http://localhost:8002",
  booking: process.env.BOOKING_SERVICE_URL ?? "http://localhost:8003",
};

const FORWARD_HEADERS = ["authorization", "content-type", "accept", "idempotency-key"];

function errorResponse(status: number, code: string, message: string) {
  return Response.json({ error: { code, message, status } }, { status });
}

async function proxy(request: NextRequest, ctx: RouteContext<"/api/[service]/[...path]">) {
  const { service, path } = await ctx.params;
  const base = SERVICES[service];
  if (!base) return errorResponse(404, "NOT_FOUND", "Неизвестный сервис");

  const target = new URL(`${base.replace(/\/$/, "")}/${path.map(encodeURIComponent).join("/")}`);
  target.search = request.nextUrl.search;

  const headers = new Headers();
  for (const name of FORWARD_HEADERS) {
    const value = request.headers.get(name);
    if (value) headers.set(name, value);
  }

  const hasBody = !["GET", "HEAD"].includes(request.method);
  try {
    const upstream = await fetch(target, {
      method: request.method,
      headers,
      body: hasBody ? await request.arrayBuffer() : undefined,
      cache: "no-store",
      signal: AbortSignal.timeout(30_000),
    });
    const responseHeaders = new Headers();
    const contentType = upstream.headers.get("content-type");
    if (contentType) responseHeaders.set("content-type", contentType);
    return new Response(upstream.status === 204 ? null : upstream.body, {
      status: upstream.status,
      headers: responseHeaders,
    });
  } catch {
    const name = ({ user: "User", hotel: "Hotel", booking: "Booking" } as Record<string, string>)[service];
    return errorResponse(
      503,
      `${service.toUpperCase()}_SERVICE_UNAVAILABLE`,
      `${name} Service временно недоступен`,
    );
  }
}

export { proxy as GET, proxy as POST, proxy as PUT, proxy as PATCH, proxy as DELETE };
