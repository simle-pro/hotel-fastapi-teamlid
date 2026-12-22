"""Промокоды, бонусы, лист ожидания и чат с отелем (REST + WebSocket)."""

import logging
from typing import Annotated

from fastapi import APIRouter, Depends, Query, WebSocket, WebSocketDisconnect, status
from pydantic import ValidationError
from sqlalchemy.ext.asyncio import async_sessionmaker

from app.api.deps import CurrentUserDep, SessionDep
from app.core.errors import AppError, ErrorResponse, Forbidden
from app.core.security import CurrentUser, decode_access_token
from app.db.session import get_session_maker
from app.schemas.extras import (
    ChatMessageIn,
    ChatMessageOut,
    ChatStart,
    ChatThreadOut,
    Loyalty,
    PromoCheck,
    PromoCodeIn,
    PromoCodeOut,
    PromoCodeUpdate,
    PublicPromo,
    UnreadCount,
    WaitlistIn,
    WaitlistOut,
)
from app.services import chat, loyalty, promos, waitlist

logger = logging.getLogger(__name__)

ERR = {"model": ErrorResponse}


def _admin(user: CurrentUser) -> None:
    if not user.is_admin:
        raise Forbidden("Промокодами управляет только администратор")


# ---------- Промокоды ----------

promo_router = APIRouter(prefix="/promo-codes", tags=["promo-codes"])


@promo_router.get(
    "/public",
    response_model=list[PublicPromo],
    summary="Промокоды, которые администратор разрешил показывать всем (без входа)",
)
async def public_promos(session: SessionDep):
    return await promos.list_public(session)


@promo_router.get(
    "/check",
    response_model=PromoCheck,
    summary="Проверить промокод перед бронью (один код — одна бронь на гостя)",
    responses={401: ERR, 409: ERR, 422: ERR},
)
async def check_promo(
    code: Annotated[str, Query(min_length=1, max_length=20)],
    user: CurrentUserDep,
    session: SessionDep,
):
    promo = await promos.find_usable(session, code, user.id)
    return PromoCheck(code=promo.code, percent=promo.percent, description=promo.description)


@promo_router.get(
    "", response_model=list[PromoCodeOut], summary="Все промокоды (admin)", responses={403: ERR}
)
async def list_promos(user: CurrentUserDep, session: SessionDep):
    _admin(user)
    return await promos.list_all(session)


@promo_router.post(
    "",
    response_model=PromoCodeOut,
    status_code=status.HTTP_201_CREATED,
    summary="Создать промокод (admin)",
    responses={403: ERR, 409: ERR, 422: ERR},
)
async def create_promo(data: PromoCodeIn, user: CurrentUserDep, session: SessionDep):
    _admin(user)
    return await promos.create(session, data)


@promo_router.patch(
    "/{promo_id}",
    response_model=PromoCodeOut,
    summary="Изменить промокод: скидку, «показывать всем», активность (admin)",
    responses={403: ERR, 404: ERR, 422: ERR},
)
async def update_promo(
    promo_id: int, data: PromoCodeUpdate, user: CurrentUserDep, session: SessionDep
):
    _admin(user)
    return await promos.update_code(session, promo_id, data)


@promo_router.delete(
    "/{promo_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Удалить промокод (admin)",
    responses={403: ERR, 404: ERR},
)
async def delete_promo(promo_id: int, user: CurrentUserDep, session: SessionDep):
    _admin(user)
    await promos.delete(session, promo_id)


# ---------- Бонусы ----------

loyalty_router = APIRouter(prefix="/loyalty", tags=["loyalty"])


@loyalty_router.get(
    "/me",
    response_model=Loyalty,
    summary="Мои баллы и уровень (Новичок, Серебро, Золото)",
    responses={401: ERR},
)
async def my_loyalty(user: CurrentUserDep, session: SessionDep):
    return await loyalty.for_user(session, user.id)


# ---------- Лист ожидания ----------

waitlist_router = APIRouter(prefix="/waitlist", tags=["waitlist"])


@waitlist_router.post(
    "",
    response_model=WaitlistOut,
    status_code=status.HTTP_201_CREATED,
    summary="Встать в лист ожидания на номер и даты (когда мест нет)",
    responses={401: ERR, 404: ERR, 409: ERR, 422: ERR, 503: ERR},
)
async def join_waitlist(data: WaitlistIn, user: CurrentUserDep, session: SessionDep):
    return await waitlist.join(session, user, data)


@waitlist_router.get(
    "", response_model=list[WaitlistOut], summary="Мой лист ожидания", responses={401: ERR}
)
async def my_waitlist(user: CurrentUserDep, session: SessionDep):
    return await waitlist.list_mine(session, user)


@waitlist_router.delete(
    "/{entry_id}",
    status_code=status.HTTP_204_NO_CONTENT,
    summary="Выйти из листа ожидания",
    responses={401: ERR, 404: ERR},
)
async def leave_waitlist(entry_id: int, user: CurrentUserDep, session: SessionDep):
    await waitlist.leave(session, user, entry_id)


# ---------- Чат ----------

chat_router = APIRouter(prefix="/chats", tags=["chat"])


@chat_router.get(
    "", response_model=list[ChatThreadOut], summary="Мои переписки", responses={401: ERR}
)
async def list_chats(user: CurrentUserDep, session: SessionDep):
    return await chat.list_threads(session, user)


@chat_router.get(
    "/unread", response_model=UnreadCount, summary="Сколько непрочитанных", responses={401: ERR}
)
async def unread(user: CurrentUserDep, session: SessionDep):
    return UnreadCount(unread=await chat.unread_total(session, user))


@chat_router.post(
    "",
    response_model=ChatThreadOut,
    summary="Написать отелю: открыть (или найти) переписку",
    responses={401: ERR, 403: ERR, 404: ERR, 503: ERR},
)
async def start_chat(data: ChatStart, user: CurrentUserDep, session: SessionDep):
    thread = await chat.start(session, user, data.hotel_id)
    return chat.to_out(thread, chat.role_in(thread, user) or "guest")


@chat_router.get(
    "/{thread_id}/messages",
    response_model=list[ChatMessageOut],
    summary="Сообщения переписки (after_id — только новые)",
    responses={401: ERR, 404: ERR},
)
async def chat_messages(
    thread_id: int,
    user: CurrentUserDep,
    session: SessionDep,
    after_id: Annotated[int, Query(ge=0)] = 0,
    limit: Annotated[int, Query(ge=1, le=200)] = 100,
):
    return await chat.messages(session, user, thread_id, after_id, limit)


@chat_router.post(
    "/{thread_id}/messages",
    response_model=ChatMessageOut,
    status_code=status.HTTP_201_CREATED,
    summary="Отправить сообщение (то же, что по WebSocket)",
    responses={401: ERR, 404: ERR, 422: ERR},
)
async def send_message(
    thread_id: int, data: ChatMessageIn, user: CurrentUserDep, session: SessionDep
):
    return await chat.post(session, user, thread_id, data.text)


@chat_router.post(
    "/{thread_id}/read",
    response_model=ChatThreadOut,
    summary="Отметить переписку прочитанной",
    responses={401: ERR, 404: ERR},
)
async def read_chat(thread_id: int, user: CurrentUserDep, session: SessionDep):
    thread = await chat.mark_read(session, user, thread_id)
    return chat.to_out(thread, chat.role_in(thread, user) or "staff")


ws_router = APIRouter()


@ws_router.websocket("/ws/chat")
async def chat_socket(
    websocket: WebSocket,
    session_maker: Annotated[async_sessionmaker, Depends(get_session_maker)],
    token: str = "",
):
    """WebSocket чата: ?token=<access-токен>.

    Клиент шлёт {"type": "send", "thread_id": 1, "text": "..."}, {"type": "read", "thread_id": 1}
    или {"type": "ping"}. Сервер присылает {"type": "message", "message": {...}, "thread": {...}},
    {"type": "read", "thread": {...}}, {"type": "pong"} и {"type": "error", "error": {...}}.
    """
    try:
        user = decode_access_token(token)
    except AppError:
        await websocket.close(code=4401, reason="unauthorized")
        return
    await websocket.accept()
    chat.hub.add(user, websocket)
    await websocket.send_json({"type": "hello", "user_id": user.id})
    try:
        while True:
            data = await websocket.receive_json()
            kind = data.get("type") if isinstance(data, dict) else None
            try:
                if kind == "send":
                    text = ChatMessageIn(text=str(data.get("text", ""))).text
                    async with session_maker() as session:
                        await chat.post(session, user, int(data["thread_id"]), text)
                elif kind == "read":
                    async with session_maker() as session:
                        await chat.mark_read(session, user, int(data["thread_id"]))
                elif kind == "ping":
                    await websocket.send_json({"type": "pong"})
            except AppError as exc:
                await websocket.send_json(
                    {"type": "error", "error": {"code": exc.code, "message": exc.message}}
                )
            except (ValidationError, KeyError, TypeError, ValueError):
                await websocket.send_json(
                    {
                        "type": "error",
                        "error": {"code": "VALIDATION_ERROR", "message": "Неверное сообщение"},
                    }
                )
    except WebSocketDisconnect:
        pass
    except Exception:  # noqa: BLE001
        logger.exception("WebSocket чата закрыт с ошибкой")
    finally:
        chat.hub.remove(user, websocket)
