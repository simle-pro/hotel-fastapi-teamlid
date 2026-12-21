from typing import Annotated, Literal

from fastapi import APIRouter, BackgroundTasks, Query, Request, status
from fastapi.responses import FileResponse

from app.api.deps import AdminUser, CurrentUser, SessionDep
from app.core.errors import AppError, InvalidToken
from app.core.security import create_access_token, create_refresh_token, decode_token
from app.models.user import ManagerStatus, User
from app.schemas.auth import LoginRequest, RefreshRequest, TokenPair
from app.schemas.user import (
    ChangePassword,
    CodeIn,
    DeleteAccount,
    ForgotPassword,
    Message,
    ResetPassword,
    UserCreate,
    UserOut,
    UserProfile,
    UserUpdate,
)
from app.services import account, avatars, notifications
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
    # Сразу отправляем код подтверждения email (вход работает и без подтверждения).
    code = await account.start_verification(session, user)
    background.add_task(notifications.send_code, user.email, "verify_email", code)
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


# ---------- Безопасность аккаунта ----------


@router.post(
    "/users/me/verify-email/send",
    response_model=Message,
    tags=["account"],
    summary="Отправить код подтверждения email (не чаще раза в минуту)",
    responses=_errors(401, 409, 429),
)
async def send_verification(
    user: CurrentUser, session: SessionDep, background: BackgroundTasks
) -> Message:
    code = await account.start_verification(session, user)
    background.add_task(notifications.send_code, user.email, "verify_email", code)
    return Message(message=f"Код отправлен на {user.email}")


@router.post(
    "/users/me/verify-email",
    response_model=UserProfile,
    tags=["account"],
    summary="Подтвердить email кодом из письма",
    responses=_errors(400, 401, 409, 422),
)
async def verify_email(data: CodeIn, user: CurrentUser, session: SessionDep) -> User:
    return await account.confirm_email(session, user, data.code)


@router.post(
    "/password/forgot",
    response_model=Message,
    tags=["account"],
    summary="Забыли пароль: отправить код на email",
    description="Ответ одинаковый, есть такой email или нет — чтобы нельзя было перебором "
    "узнать, кто зарегистрирован.",
    responses=_errors(422),
)
async def forgot_password(
    data: ForgotPassword, session: SessionDep, background: BackgroundTasks
) -> Message:
    user = await user_service.get_by_email(session, data.email)
    if user is not None:
        try:
            code = await account.issue_code(session, user, account.CodePurpose.RESET_PASSWORD)
        except AppError:
            pass  # слишком часто — молча, ответ тот же
        else:
            background.add_task(notifications.send_code, user.email, "reset_password", code)
    return Message(message="Если такой email зарегистрирован, мы отправили на него код")


@router.post(
    "/password/reset",
    response_model=Message,
    tags=["account"],
    summary="Задать новый пароль по коду из письма",
    responses=_errors(400, 422),
)
async def reset_password(data: ResetPassword, session: SessionDep) -> Message:
    user = await user_service.get_by_email(session, data.email)
    await account.reset_password(session, user, data.code, data.new_password)
    return Message(message="Пароль изменён. Войдите с новым паролем")


@router.post(
    "/users/me/password",
    response_model=Message,
    tags=["account"],
    summary="Сменить пароль (нужен текущий)",
    responses=_errors(400, 401, 422),
)
async def change_password(data: ChangePassword, user: CurrentUser, session: SessionDep) -> Message:
    await account.change_password(session, user, data.current_password, data.new_password)
    return Message(message="Пароль изменён")


@router.post(
    "/users/me/delete",
    status_code=status.HTTP_204_NO_CONTENT,
    tags=["account"],
    summary="Удалить свой аккаунт (нужен пароль). Администратор удалить себя не может",
    responses=_errors(400, 401, 403, 422),
)
async def delete_me(data: DeleteAccount, user: CurrentUser, session: SessionDep) -> None:
    avatar = user.avatar_url
    await account.delete_account(session, user, data.password)
    avatars.remove(avatar)


# ---------- Аватар ----------

AVATAR_BODY = {
    "requestBody": {
        "required": True,
        "content": {
            t: {"schema": {"type": "string", "format": "binary"}}
            for t in avatars.MEDIA_TYPES.values()
        },
    }
}


@router.put(
    "/users/me/avatar",
    response_model=UserProfile,
    tags=["users"],
    summary="Загрузить аватар с диска (тело запроса — сам файл JPEG/PNG/WebP до 2 МБ)",
    responses=_errors(401, 413, 415),
    openapi_extra=AVATAR_BODY,
)
async def upload_avatar(request: Request, user: CurrentUser, session: SessionDep) -> User:
    data = await request.body()
    if len(data) > avatars.MAX_BYTES:
        raise AppError("FILE_TOO_LARGE", "Фото больше 2 МБ", 413)
    ext = avatars.detect(data)
    if ext is None:
        raise AppError("UNSUPPORTED_MEDIA", "Нужен файл JPEG, PNG или WebP", 415)
    old = user.avatar_url
    user.avatar_url = avatars.save(data, ext)
    await session.commit()
    await session.refresh(user)
    avatars.remove(old)
    return user


@router.delete(
    "/users/me/avatar",
    response_model=UserProfile,
    tags=["users"],
    summary="Удалить аватар",
    responses=_errors(401),
)
async def delete_avatar(user: CurrentUser, session: SessionDep) -> User:
    old = user.avatar_url
    user.avatar_url = None
    await session.commit()
    await session.refresh(user)
    avatars.remove(old)
    return user


@router.get("/avatars/{name}", include_in_schema=False)
async def avatar_file(name: str) -> FileResponse:
    path = avatars.resolve(name)
    if path is None:
        raise AppError("NOT_FOUND", "Файл не найден", 404)
    return FileResponse(
        path,
        media_type=avatars.MEDIA_TYPES[path.suffix.lstrip(".")],
        headers={"Cache-Control": "public, max-age=31536000, immutable"},
    )
