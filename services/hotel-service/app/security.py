from hmac import compare_digest
from typing import Annotated

import jwt
from fastapi import Depends
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from .config import settings
from .errors import ServiceError

bearer = HTTPBearer(auto_error=False)
Credentials = Annotated[HTTPAuthorizationCredentials | None, Depends(bearer)]

STAFF_ROLES = {"admin", "manager"}


def token(auth):
    if auth is None:
        raise ServiceError(401, "NOT_AUTHENTICATED", "Требуется Bearer-токен")
    return auth.credentials


def user(auth: Credentials) -> dict:
    """Любой пользователь с действительным access-токеном User Service."""
    try:
        claims = jwt.decode(
            token(auth),
            settings.jwt_secret_key.get_secret_value(),
            algorithms=["HS256"],
            options={"require": ["sub", "role", "exp", "type"]},
        )
        claims["user_id"] = int(claims["sub"])
    except jwt.ExpiredSignatureError:
        raise ServiceError(401, "TOKEN_EXPIRED", "Срок действия токена истёк")
    except (jwt.InvalidTokenError, TypeError, ValueError):
        raise ServiceError(401, "INVALID_TOKEN", "Недействительный JWT")
    if claims["type"] != "access":
        raise ServiceError(401, "INVALID_TOKEN", "Ожидался access-токен")
    return claims


User = Annotated[dict, Depends(user)]


def staff(claims: User) -> dict:
    """Администратор или менеджер (владелец отелей)."""
    if claims["role"] not in STAFF_ROLES:
        raise ServiceError(
            403, "FORBIDDEN", "Требуются права администратора или менеджера"
        )
    return claims


Staff = Annotated[dict, Depends(staff)]


def admin(claims: User) -> dict:
    if claims["role"] != "admin":
        raise ServiceError(403, "FORBIDDEN", "Требуются права администратора")
    return claims


def ensure_owner(claims: dict, hotel) -> None:
    """Админ управляет всеми отелями, менеджер — только своими."""
    if claims["role"] == "admin":
        return
    if claims["role"] == "manager" and hotel.owner_id == claims["user_id"]:
        return
    raise ServiceError(403, "FORBIDDEN", "Можно изменять только свои отели")


def booking(auth: Credentials):
    if not compare_digest(
        token(auth).encode(), settings.booking_service_token.get_secret_value().encode()
    ):
        raise ServiceError(403, "FORBIDDEN", "Требуется токен Booking Service")
