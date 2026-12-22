"""Единый формат ошибок (ТЗ, раздел 3.6):

{"error": {"code": "BOOKING_NOT_FOUND", "message": "...", "status": 404}}
"""

import logging

from fastapi import FastAPI, Request, status
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from pydantic import BaseModel
from starlette.exceptions import HTTPException as StarletteHTTPException

logger = logging.getLogger(__name__)


class AppError(Exception):
    def __init__(self, code: str, message: str, status_code: int) -> None:
        super().__init__(message)
        self.code = code
        self.message = message
        self.status_code = status_code


class NotAuthenticated(AppError):
    def __init__(self) -> None:
        super().__init__("NOT_AUTHENTICATED", "Требуется авторизация", 401)


class InvalidToken(AppError):
    def __init__(self, message: str = "Недействительный токен") -> None:
        super().__init__("INVALID_TOKEN", message, 401)


class TokenExpired(AppError):
    def __init__(self) -> None:
        super().__init__("TOKEN_EXPIRED", "Срок действия токена истёк", 401)


class Forbidden(AppError):
    def __init__(self, message: str = "Недостаточно прав") -> None:
        super().__init__("FORBIDDEN", message, 403)


class UserNotFound(AppError):
    def __init__(self) -> None:
        super().__init__("USER_NOT_FOUND", "Пользователь с указанным ID не найден", 404)


class RoomNotFound(AppError):
    def __init__(self) -> None:
        super().__init__("ROOM_NOT_FOUND", "Номер с указанным ID не найден", 404)


class RoomNotAvailable(AppError):
    def __init__(self) -> None:
        super().__init__(
            "ROOM_NOT_AVAILABLE", "На выбранные даты нет свободных номеров этого типа", 409
        )


class BookingNotFound(AppError):
    def __init__(self) -> None:
        super().__init__("BOOKING_NOT_FOUND", "Бронирование с указанным ID не найдено", 404)


class BookingAlreadyCancelled(AppError):
    def __init__(self) -> None:
        super().__init__("BOOKING_ALREADY_CANCELLED", "Бронирование уже отменено", 409)


class BookingCannotBeCancelled(AppError):
    def __init__(self) -> None:
        super().__init__(
            "BOOKING_CANNOT_BE_CANCELLED",
            "Бронирование нельзя отменить в день заезда или после него",
            409,
        )


class BookingCannotBeChanged(AppError):
    def __init__(self, message: str = "Даты можно изменить только до дня заезда") -> None:
        super().__init__("BOOKING_CANNOT_BE_CHANGED", message, 409)


class IdempotencyKeyConflict(AppError):
    def __init__(self) -> None:
        super().__init__(
            "IDEMPOTENCY_KEY_CONFLICT",
            "Idempotency-Key уже использован для другого бронирования",
            409,
        )


class PromoCodeInvalid(AppError):
    def __init__(self, message: str = "Промокод не найден или больше не действует") -> None:
        super().__init__("PROMO_CODE_INVALID", message, 422)


class PromoCodeAlreadyUsed(AppError):
    def __init__(self) -> None:
        super().__init__("PROMO_CODE_ALREADY_USED", "Вы уже использовали этот промокод", 409)


class PromoCodeExists(AppError):
    def __init__(self) -> None:
        super().__init__("PROMO_CODE_EXISTS", "Такой промокод уже есть", 409)


class PromoCodeNotFound(AppError):
    def __init__(self) -> None:
        super().__init__("PROMO_CODE_NOT_FOUND", "Промокод не найден", 404)


class WaitlistConflict(AppError):
    def __init__(self, message: str) -> None:
        super().__init__("WAITLIST_CONFLICT", message, 409)


class WaitlistNotFound(AppError):
    def __init__(self) -> None:
        super().__init__("WAITLIST_NOT_FOUND", "Запись в листе ожидания не найдена", 404)


class ChatNotFound(AppError):
    def __init__(self) -> None:
        super().__init__("CHAT_NOT_FOUND", "Переписка не найдена", 404)


class HotelNotFound(AppError):
    def __init__(self) -> None:
        super().__init__("HOTEL_NOT_FOUND", "Отель не найден", 404)


class ServiceUnavailable(AppError):
    """Другой сервис не ответил даже после повторных попыток."""

    def __init__(self, service: str) -> None:
        name = {"user": "User Service", "hotel": "Hotel Service"}[service]
        super().__init__(
            f"{service.upper()}_SERVICE_UNAVAILABLE",
            f"{name} временно недоступен, попробуйте позже",
            503,
        )


class ServiceError(AppError):
    """Другой сервис ответил неожиданным образом (5xx, 403 на сервисный токен и т.п.)."""

    def __init__(self, service: str) -> None:
        name = {"user": "User Service", "hotel": "Hotel Service"}[service]
        super().__init__(
            f"{service.upper()}_SERVICE_ERROR", f"{name} вернул некорректный ответ", 502
        )


_HTTP_CODES = {
    400: "BAD_REQUEST",
    401: "NOT_AUTHENTICATED",
    403: "FORBIDDEN",
    404: "NOT_FOUND",
    405: "METHOD_NOT_ALLOWED",
    409: "CONFLICT",
    422: "VALIDATION_ERROR",
}


def error_body(code: str, message: str, status_code: int) -> dict:
    return {"error": {"code": code, "message": message, "status": status_code}}


async def app_error_handler(_: Request, exc: AppError) -> JSONResponse:
    headers = {"WWW-Authenticate": "Bearer"} if exc.status_code == 401 else None
    return JSONResponse(
        error_body(exc.code, exc.message, exc.status_code), exc.status_code, headers=headers
    )


async def http_error_handler(_: Request, exc: StarletteHTTPException) -> JSONResponse:
    code = _HTTP_CODES.get(exc.status_code, "HTTP_ERROR")
    message = exc.detail if isinstance(exc.detail, str) else code
    return JSONResponse(
        error_body(code, message, exc.status_code), exc.status_code, headers=exc.headers
    )


async def validation_error_handler(_: Request, exc: RequestValidationError) -> JSONResponse:
    parts = []
    for err in exc.errors():
        loc = ".".join(str(p) for p in err.get("loc", []) if p != "body")
        parts.append(f"{loc}: {err.get('msg')}" if loc else str(err.get("msg")))
    message = "; ".join(parts) or "Некорректные данные запроса"
    return JSONResponse(error_body("VALIDATION_ERROR", message, 422), 422)


async def unhandled_error_handler(_: Request, exc: Exception) -> JSONResponse:
    logger.exception("Unhandled error", exc_info=exc)
    return JSONResponse(
        error_body("INTERNAL_ERROR", "Внутренняя ошибка сервера", 500),
        status.HTTP_500_INTERNAL_SERVER_ERROR,
    )


def register_error_handlers(app: FastAPI) -> None:
    app.add_exception_handler(AppError, app_error_handler)
    app.add_exception_handler(StarletteHTTPException, http_error_handler)
    app.add_exception_handler(RequestValidationError, validation_error_handler)
    app.add_exception_handler(Exception, unhandled_error_handler)


class ErrorDetail(BaseModel):
    code: str
    message: str
    status: int


class ErrorResponse(BaseModel):
    """Схема ошибки для Swagger."""

    error: ErrorDetail
