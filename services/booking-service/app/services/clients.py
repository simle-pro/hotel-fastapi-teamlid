"""Вызовы User Service и Hotel Service по HTTP (httpx.AsyncClient).

Временные сбои (обрыв соединения, тайм-аут, 502/503/504) повторяются с экспоненциальной
задержкой. Повтор безопасен: чтения идемпотентны, а PATCH /rooms/{id}/availability
идемпотентен по booking_key (см. docs/api-contracts.md).
"""

import asyncio
import logging
from dataclasses import dataclass
from datetime import date
from decimal import Decimal
from typing import Literal

import httpx

from app.core.config import settings
from app.core.errors import (
    AppError,
    HotelNotFound,
    InvalidToken,
    RoomNotAvailable,
    RoomNotFound,
    ServiceError,
    ServiceUnavailable,
    UserNotFound,
)

logger = logging.getLogger(__name__)

Service = Literal["user", "hotel"]
RETRYABLE_STATUSES = {502, 503, 504}

_client: httpx.AsyncClient | None = None


def get_http_client() -> httpx.AsyncClient:
    global _client
    if _client is None or _client.is_closed:
        _client = httpx.AsyncClient(timeout=settings.http_timeout)
    return _client


async def close_http_client() -> None:
    global _client
    if _client is not None:
        await _client.aclose()
        _client = None


async def request_with_retry(service: Service, method: str, url: str, **kwargs) -> httpx.Response:
    attempts = settings.http_retries
    for attempt in range(1, attempts + 1):
        try:
            response = await get_http_client().request(method, url, **kwargs)
        except httpx.TransportError as exc:  # ConnectError, тайм-ауты, обрыв соединения
            reason = f"{type(exc).__name__}: {exc}"
        else:
            if response.status_code not in RETRYABLE_STATUSES:
                return response
            reason = f"HTTP {response.status_code}"

        logger.warning("%s %s → %s (попытка %d из %d)", method, url, reason, attempt, attempts)
        if attempt < attempts:
            await asyncio.sleep(settings.http_backoff * 2 ** (attempt - 1))
    raise ServiceUnavailable(service)


def _error_code(response: httpx.Response) -> str | None:
    try:
        return response.json()["error"]["code"]
    except (ValueError, KeyError, TypeError):
        return None


def _error_message(response: httpx.Response) -> str | None:
    try:
        return response.json()["error"]["message"]
    except (ValueError, KeyError, TypeError):
        return None


# ---------- User Service ----------


@dataclass(frozen=True)
class UserInfo:
    id: int
    email: str
    first_name: str | None
    last_name: str | None
    role: str


async def get_user(user_id: int, token: str) -> UserInfo:
    """GET /users/{id} — пробрасываем access-токен пользователя (так требует User Service)."""
    response = await request_with_retry(
        "user",
        "GET",
        f"{settings.user_service_url}/users/{user_id}",
        headers={"Authorization": f"Bearer {token}"},
    )
    if response.status_code == 200:
        data = response.json()
        return UserInfo(
            id=int(data["id"]),
            email=data["email"],
            first_name=data.get("first_name"),
            last_name=data.get("last_name"),
            role=data.get("role", "guest"),
        )
    if response.status_code == 404:
        raise UserNotFound()
    if response.status_code == 401:
        code = _error_code(response)
        if code in {"TOKEN_EXPIRED", "INVALID_TOKEN", "NOT_AUTHENTICATED"}:
            raise AppError(code, _error_message(response) or "Недействительный токен", 401)
        raise InvalidToken()
    logger.error("User Service: неожиданный ответ %s %s", response.status_code, response.text)
    raise ServiceError("user")


# ---------- Hotel Service ----------


@dataclass(frozen=True)
class RoomInfo:
    id: int
    hotel_id: int
    hotel_name: str
    city: str
    room_type: str
    price_per_night: Decimal
    currency: str
    available_rooms: int


def _room_from_json(data: dict) -> RoomInfo:
    return RoomInfo(
        id=int(data["id"]),
        hotel_id=int(data["hotel_id"]),
        hotel_name=data["hotel_name"],
        city=data["city"],
        room_type=data["room_type"],
        # Через str, чтобы не потерять точность: 120.1 → Decimal("120.1"), а не 120.0999…
        price_per_night=Decimal(str(data["price_per_night"])),
        currency=data["currency"],
        available_rooms=int(data["available_rooms"]),
    )


async def get_room(room_id: int, check_in: date, check_out: date) -> RoomInfo:
    """GET /rooms/{id}?check_in&check_out — цена и остаток на конкретные даты."""
    response = await request_with_retry(
        "hotel",
        "GET",
        f"{settings.hotel_service_url}/rooms/{room_id}",
        params={"check_in": check_in.isoformat(), "check_out": check_out.isoformat()},
    )
    if response.status_code == 200:
        return _room_from_json(response.json())
    if response.status_code == 404:
        raise RoomNotFound()
    if response.status_code == 422:
        raise AppError("VALIDATION_ERROR", _error_message(response) or "Некорректные даты", 422)
    logger.error("Hotel Service: неожиданный ответ %s %s", response.status_code, response.text)
    raise ServiceError("hotel")


async def change_availability(
    room_id: int,
    booking_key: str,
    delta: Literal[-1, 1],
    check_in: date,
    check_out: date,
    user_id: int | None = None,
) -> httpx.Response:
    body = {
        "booking_key": booking_key,
        "delta": delta,
        "check_in": check_in.isoformat(),
        "check_out": check_out.isoformat(),
    }
    if user_id is not None:
        # Hotel Service запоминает, кто бронировал: так он разрешает гостю отзыв об отеле.
        body["user_id"] = user_id
    return await request_with_retry(
        "hotel",
        "PATCH",
        f"{settings.hotel_service_url}/rooms/{room_id}/availability",
        headers={"Authorization": f"Bearer {settings.booking_service_token}"},
        json=body,
    )


async def reserve_room(
    room_id: int,
    booking_key: str,
    check_in: date,
    check_out: date,
    user_id: int | None = None,
) -> None:
    """Атомарно занять один номер на все ночи (delta = -1). Повтор с тем же ключом безопасен."""
    response = await change_availability(room_id, booking_key, -1, check_in, check_out, user_id)
    if response.status_code == 200:
        return
    if response.status_code == 409:
        raise RoomNotAvailable()
    if response.status_code == 404:
        raise RoomNotFound()
    logger.error(
        "Hotel Service: занять номер не удалось %s %s", response.status_code, response.text
    )
    raise ServiceError("hotel")


async def release_room(room_id: int, booking_key: str, check_in: date, check_out: date) -> None:
    """Вернуть номер в доступные (delta = +1).

    409 от Hotel Service здесь означает «под этим ключом номер не занят» (занятие не прошло
    или уже отменено) — для нас это тоже успешный итог: номер не удерживается.
    404 — номер удалён из каталога, удерживать нечего.
    """
    response = await change_availability(room_id, booking_key, 1, check_in, check_out)
    if response.status_code in (200, 404, 409):
        return
    logger.error(
        "Hotel Service: вернуть номер не удалось %s %s", response.status_code, response.text
    )
    raise ServiceError("hotel")


@dataclass(frozen=True)
class HotelInfo:
    id: int
    name: str
    owner_id: int | None


async def get_hotel(hotel_id: int) -> HotelInfo:
    """GET /hotels/{id} — название и владелец (менеджер) отеля: нужны для чата."""
    response = await request_with_retry(
        "hotel", "GET", f"{settings.hotel_service_url}/hotels/{hotel_id}"
    )
    if response.status_code == 200:
        data = response.json()
        owner = data.get("owner_id")
        return HotelInfo(
            id=int(data["id"]), name=data["name"], owner_id=int(owner) if owner else None
        )
    if response.status_code == 404:
        raise HotelNotFound()
    logger.error("Hotel Service: неожиданный ответ %s %s", response.status_code, response.text)
    raise ServiceError("hotel")
