from typing import Annotated, Literal

from fastapi import APIRouter, BackgroundTasks, Query, status

from app.api.deps import AdminUser, CurrentUser, SessionDep
from app.core.errors import InvalidToken
from app.core.security import create_access_token, create_refresh_token, decode_token
from app.models.user import ManagerStatus, User
from app.schemas.auth import LoginRequest, RefreshRequest, TokenPair
from app.schemas.user import UserCreate, UserOut, UserProfile, UserUpdate
from app.services import notifications
from app.services import users as user_service

router = APIRouter()

ERROR_EXAMPLE = {
    "application/json": {
        "example": {"error": {"code": "ERROR_CODE", "message": "Описание ошибки", "status": 400}}
    }
}


def _errors(*codes: int) -> dict:
    return {
        code: {"description": "Ошибка в едином формате", "content": ERROR_EXAMPLE} for code in codes
    }


def _tokens_for(user: User) -> TokenPair:
    return TokenPair(
        access_token=create_access_token(user.id, user.email, user.role),
        refresh_token=create_refresh_token(user.id, user.email, user.role),
    )


@router.post(
    "/register",
    response_model=UserProfile,
    status_code=status.HTTP_201_CREATED,
    tags=["auth"],
    summary="Регистрация нового пользователя",
    responses=_errors(409, 422),
)
async def register(data: UserCreate, session: SessionDep, background: BackgroundTasks) -> User:
    user = await user_service.create_user(session, data)
    if data.as_manager:
        background.add_task(
            notifications.notify_admin_new_request, user.email, user.first_name, user.last_name
        )
    return user


@router.post(
    "/login",
    response_model=TokenPair,
    tags=["auth"],
    summary="Аутентификация, выдача access- и refresh-токенов",
    responses=_errors(401, 422),
)
async def login(data: LoginRequest, session: SessionDep) -> TokenPair:
    user = await user_service.authenticate(session, data.email, data.password)
    return _tokens_for(user)


@router.post(
    "/refresh",
    response_model=TokenPair,
    tags=["auth"],
    summary="Обновление access-токена по refresh-токену",
    responses=_errors(401, 422),
)
async def refresh(data: RefreshRequest, session: SessionDep) -> TokenPair:
    payload = decode_token(data.refresh_token, expected_type="refresh")
    user = await user_service.get_by_id(session, int(payload["sub"]))
    if user is None:
        raise InvalidToken("Пользователь из токена не существует")
    # роль и email берутся из БД, поэтому новый токен содержит актуальные данные
    return _tokens_for(user)


@router.get(
    "/users/me",
    response_model=UserProfile,
    tags=["users"],
    summary="Профиль текущего пользователя",
    responses=_errors(401),
)
async def read_me(user: CurrentUser) -> User:
    return user


@router.get(
    "/users/{user_id}",
    response_model=UserOut,
    tags=["users"],
    summary="Пользователь по id (для других сервисов)",
    responses=_errors(401, 404),
)
async def read_user(user_id: int, session: SessionDep, _: CurrentUser) -> User:
    return await user_service.get_or_404(session, user_id)


@router.put(
    "/users/{user_id}",
    response_model=UserProfile,
    tags=["users"],
    summary="Обновление профиля (свой — любой пользователь, чужой и роль — только admin)",
    responses=_errors(401, 403, 404, 422),
)
async def update_user(
    user_id: int, data: UserUpdate, session: SessionDep, actor: CurrentUser
) -> User:
    target = await user_service.get_or_404(session, user_id)
    return await user_service.update_user(session, target, data, actor)


# ---------- Заявки на роль менеджера ----------


@router.post(
    "/users/me/manager-request",
    response_model=UserProfile,
    tags=["managers"],
    summary="Подать заявку на роль менеджера (из профиля)",
    responses=_errors(401, 409),
)
async def request_manager(
    user: CurrentUser, session: SessionDep, background: BackgroundTasks
) -> User:
    user = await user_service.request_manager(session, user)
    background.add_task(
        notifications.notify_admin_new_request, user.email, user.first_name, user.last_name
    )
    return user


@router.get(
    "/manager-requests",
    response_model=list[UserProfile],
    tags=["managers"],
    summary="Заявки менеджеров (только admin). По умолчанию — ожидающие решения",
    responses=_errors(401, 403),
)
async def list_manager_requests(
    session: SessionDep,
    _: AdminUser,
    status_filter: Annotated[
        Literal["pending", "approved", "rejected", "all"], Query(alias="status")
    ] = "pending",
) -> list[User]:
    status = None if status_filter == "all" else ManagerStatus(status_filter)
    return await user_service.list_manager_requests(session, status)


@router.post(
    "/manager-requests/{user_id}/approve",
    response_model=UserProfile,
    tags=["managers"],
    summary="Принять заявку: пользователь получает роль manager (только admin)",
    responses=_errors(401, 403, 404, 409),
)
async def approve_manager(
    user_id: int, session: SessionDep, _: AdminUser, background: BackgroundTasks
) -> User:
    user = await user_service.decide_manager_request(session, user_id, approve=True)
    background.add_task(notifications.notify_user_decision, user.email, True)
    return user


@router.post(
    "/manager-requests/{user_id}/reject",
    response_model=UserProfile,
    tags=["managers"],
    summary="Отклонить заявку (только admin)",
    responses=_errors(401, 403, 404, 409),
)
async def reject_manager(
    user_id: int, session: SessionDep, _: AdminUser, background: BackgroundTasks
) -> User:
    user = await user_service.decide_manager_request(session, user_id, approve=False)
    background.add_task(notifications.notify_user_decision, user.email, False)
    return user
