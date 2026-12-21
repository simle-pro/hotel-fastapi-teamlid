"""Единый формат ошибок (ТЗ, раздел 3.6):

{"error": {"code": "USER_NOT_FOUND", "message": "...", "status": 404}}
"""

import logging

from fastapi import FastAPI, Request, status
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from starlette.exceptions import HTTPException as StarletteHTTPException

logger = logging.getLogger(__name__)


class AppError(Exception):
    def __init__(self, code: str, message: str, status_code: int) -> None:
        super().__init__(message)
        self.code = code
        self.message = message
        self.status_code = status_code


class UserNotFound(AppError):
    def __init__(self) -> None:
        super().__init__("USER_NOT_FOUND", "Пользователь с указанным ID не найден", 404)


class EmailAlreadyExists(AppError):
    def __init__(self) -> None:
        super().__init__("EMAIL_ALREADY_EXISTS", "Пользователь с таким email уже существует", 409)


class InvalidCredentials(AppError):
    def __init__(self) -> None:
        super().__init__("INVALID_CREDENTIALS", "Неверный email или пароль", 401)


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


class ManagerRequestConflict(AppError):
    def __init__(self, message: str) -> None:
        super().__init__("MANAGER_REQUEST_CONFLICT", message, 409)


class WrongPassword(AppError):
    """400, а не 401: клиенты на 401 пытаются обновить токен и выходят из аккаунта."""

    def __init__(self, message: str = "Пароль неверный") -> None:
        super().__init__("WRONG_PASSWORD", message, 400)


class InvalidCode(AppError):
    def __init__(self, message: str = "Код неверный или устарел. Запросите новый") -> None:
        super().__init__("INVALID_CODE", message, 400)


class TooManyRequests(AppError):
    def __init__(self, message: str = "Слишком часто. Попробуйте через минуту") -> None:
        super().__init__("TOO_MANY_REQUESTS", message, 429)


class AlreadyVerified(AppError):
    def __init__(self) -> None:
        super().__init__("EMAIL_ALREADY_VERIFIED", "Email уже подтверждён", 409)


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
