from hmac import compare_digest
import jwt
from fastapi import Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from .config import settings

bearer = HTTPBearer(auto_error=False)


def token(auth):
    if auth is None:
        raise HTTPException(401, "Требуется Bearer-токен")
    return auth.credentials


def admin(auth: HTTPAuthorizationCredentials | None = Depends(bearer)):
    try:
        claims = jwt.decode(
            token(auth),
            settings.jwt_secret_key.get_secret_value(),
            algorithms=["HS256"],
            options={"require": ["sub", "role", "exp", "type"]},
        )
        int(claims["sub"])
    except jwt.ExpiredSignatureError:
        raise HTTPException(401, "Срок действия токена истёк")
    except (jwt.InvalidTokenError, TypeError, ValueError):
        raise HTTPException(401, "Недействительный JWT")
    if claims["type"] != "access":
        raise HTTPException(401, "Ожидался access-токен")
    if claims["role"] != "admin":
        raise HTTPException(403, "Требуются права администратора")


def booking(auth: HTTPAuthorizationCredentials | None = Depends(bearer)):
    if not compare_digest(
        token(auth).encode(), settings.booking_service_token.get_secret_value().encode()
    ):
        raise HTTPException(403, "Требуется токен Booking Service")
