from typing import Annotated

from fastapi import Depends
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.errors import Forbidden, InvalidToken, NotAuthenticated
from app.core.security import decode_token
from app.db.session import get_session
from app.models.user import User, UserRole
from app.services import users as user_service

bearer_scheme = HTTPBearer(auto_error=False)

SessionDep = Annotated[AsyncSession, Depends(get_session)]


async def get_current_user(
    session: SessionDep,
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(bearer_scheme)],
) -> User:
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise NotAuthenticated()
    payload = decode_token(credentials.credentials, expected_type="access")
    user = await user_service.get_by_id(session, int(payload["sub"]))
    if user is None:
        raise InvalidToken("Пользователь из токена не существует")
    return user


CurrentUser = Annotated[User, Depends(get_current_user)]


async def require_admin(user: CurrentUser) -> User:
    if user.role != UserRole.ADMIN:
        raise Forbidden("Требуются права администратора")
    return user


AdminUser = Annotated[User, Depends(require_admin)]
