"""Проверка JWT, выпущенного User Service (контракт 4.4).

Booking Service токены не выпускает: подпись проверяется общим секретом JWT_SECRET_KEY.
"""

from dataclasses import dataclass

import jwt

from app.core.config import settings
from app.core.errors import InvalidToken, TokenExpired


@dataclass(frozen=True)
class CurrentUser:
    id: int
    email: str
    role: str
    token: str  # исходный access-токен: пробрасывается в User Service

    @property
    def is_admin(self) -> bool:
        return self.role == "admin"


def decode_access_token(token: str) -> CurrentUser:
    try:
        payload = jwt.decode(
            token,
            settings.jwt_secret_key,
            algorithms=[settings.jwt_algorithm],
            options={"require": ["sub", "exp"]},
        )
    except jwt.ExpiredSignatureError as exc:
        raise TokenExpired() from exc
    except jwt.PyJWTError as exc:
        raise InvalidToken() from exc

    # Refresh-токен подписан тем же секретом — принимаем только access.
    if payload.get("type", "access") != "access":
        raise InvalidToken("Ожидался access-токен")
    try:
        user_id = int(payload["sub"])
    except (TypeError, ValueError) as exc:
        raise InvalidToken() from exc

    return CurrentUser(
        id=user_id,
        email=str(payload.get("email", "")),
        role=str(payload.get("role", "guest")),
        token=token,
    )
