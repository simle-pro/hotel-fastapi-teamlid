from hmac import compare_digest
from typing import Annotated

import jwt
from fastapi import Depends
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from .config import settings
from .errors import ServiceError

bearer = HTTPBearer(auto_error=False)
Credentials = Annotated[HTTPAuthorizationCredentials | None, Depends(bearer)]


def token(auth):
    if auth is None:
        raise ServiceError(401, "NOT_AUTHENTICATED", "Требуется Bearer-токен")
    return auth.credentials


def admin(auth: Credentials):
    try:
        claims = jwt.decode(
            token(auth),
            settings.jwt_secret_key.get_secret_value(),
            algorithms=["HS256"],
            options={"require": ["sub", "role", "exp", "type"]},
        )
        int(claims["sub"])
    except jwt.ExpiredSignatureError:
        raise ServiceError(401, "TOKEN_EXPIRED", "Срок действия токена истёк")
    except (jwt.InvalidTokenError, TypeError, ValueError):
        raise ServiceError(401, "INVALID_TOKEN", "Недействительный JWT")
    if claims["type"] != "access":
        raise ServiceError(401, "INVALID_TOKEN", "Ожидался access-токен")
    if claims["role"] != "admin":
        raise ServiceError(403, "FORBIDDEN", "Требуются права администратора")


def booking(auth: Credentials):
    if not compare_digest(
        token(auth).encode(), settings.booking_service_token.get_secret_value().encode()
    ):
        raise ServiceError(403, "FORBIDDEN", "Требуется токен Booking Service")
