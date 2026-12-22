"""Чат гостя с менеджером отеля.

Переписка — одна на пару «гость — отель». Пишут гость и «персонал»: владелец отеля (менеджер)
или администратор. Сообщения сохраняются в БД и сразу рассылаются по WebSocket всем
участникам, кто сейчас онлайн (ConnectionHub). Без WebSocket всё работает и через REST.
"""

import asyncio
import logging
from collections import defaultdict
from datetime import UTC, datetime

from fastapi import WebSocket
from sqlalchemy import func, or_, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.errors import ChatNotFound, Forbidden
from app.core.security import CurrentUser
from app.models.extras import ChatMessage, ChatThread
from app.schemas.extras import ChatMessageOut, ChatThreadOut
from app.services import clients

logger = logging.getLogger(__name__)

PREVIEW_LENGTH = 120


# ---------- Онлайн-подключения ----------


class ConnectionHub:
    """Кто сейчас подключён по WebSocket: user_id → сокеты (вкладки, телефон)."""

    def __init__(self) -> None:
        self._sockets: dict[int, set[WebSocket]] = defaultdict(set)
        self._admins: set[int] = set()

    def add(self, user: CurrentUser, ws: WebSocket) -> None:
        self._sockets[user.id].add(ws)
        if user.is_admin:
            self._admins.add(user.id)

    def remove(self, user: CurrentUser, ws: WebSocket) -> None:
        sockets = self._sockets.get(user.id)
        if sockets is None:
            return
        sockets.discard(ws)
        if not sockets:
            self._sockets.pop(user.id, None)
            self._admins.discard(user.id)

    def online(self, user_id: int) -> bool:
        return bool(self._sockets.get(user_id))

    async def send(self, user_id: int, payload: dict) -> None:
        for ws in list(self._sockets.get(user_id, ())):
            try:
                await ws.send_json(payload)
            except Exception:  # noqa: BLE001 — закрытый сокет просто пропускаем
                self._sockets[user_id].discard(ws)

    def admins(self) -> set[int]:
        return set(self._admins)


hub = ConnectionHub()


# ---------- Права ----------


def role_in(thread: ChatThread, user: CurrentUser) -> str | None:
    """guest / staff — кем пользователь является в переписке; None — посторонний."""
    if thread.guest_id == user.id:
        return "guest"
    if thread.owner_id == user.id or user.is_admin:
        return "staff"
    return None


def to_out(thread: ChatThread, me: str) -> ChatThreadOut:
    out = ChatThreadOut.model_validate(thread)
    out.me = me  # type: ignore[assignment]
    out.unread = thread.guest_unread if me == "guest" else thread.staff_unread
    return out


async def get_thread(
    session: AsyncSession, user: CurrentUser, thread_id: int
) -> tuple[ChatThread, str]:
    thread = await session.get(ChatThread, thread_id)
    role = role_in(thread, user) if thread else None
    if thread is None or role is None:
        raise ChatNotFound()
    return thread, role


# ---------- Операции ----------


async def start(session: AsyncSession, user: CurrentUser, hotel_id: int) -> ChatThread:
    """Открыть (или найти) переписку гостя с отелем."""
    existing = await session.scalar(
        select(ChatThread).where(ChatThread.hotel_id == hotel_id, ChatThread.guest_id == user.id)
    )
    if existing is not None:
        return existing
    hotel = await clients.get_hotel(hotel_id)
    if hotel.owner_id == user.id:
        raise Forbidden("Это ваш отель: гости напишут вам сами")
    guest = await clients.get_user(user.id, user.token)
    name = " ".join(p for p in (guest.first_name, guest.last_name) if p) or guest.email
    thread = ChatThread(
        hotel_id=hotel.id,
        hotel_name=hotel.name,
        owner_id=hotel.owner_id,
        guest_id=user.id,
        guest_name=name,
    )
    session.add(thread)
    try:
        await session.commit()
    except IntegrityError:  # параллельный запрос успел создать ту же переписку
        await session.rollback()
        thread = await session.scalar(
            select(ChatThread).where(
                ChatThread.hotel_id == hotel_id, ChatThread.guest_id == user.id
            )
        )
        if thread is None:
            raise
    await session.refresh(thread)
    return thread


def _visible_to(user: CurrentUser):
    if user.is_admin:
        return True
    return or_(ChatThread.guest_id == user.id, ChatThread.owner_id == user.id)


async def list_threads(session: AsyncSession, user: CurrentUser) -> list[ChatThreadOut]:
    query = (
        select(ChatThread)
        .where(_visible_to(user))
        .order_by(
            func.coalesce(ChatThread.last_message_at, ChatThread.created_at).desc(),
            ChatThread.id.desc(),
        )
        .limit(200)
    )
    threads = (await session.scalars(query)).all()
    return [to_out(t, role_in(t, user) or "staff") for t in threads]


async def unread_total(session: AsyncSession, user: CurrentUser) -> int:
    total = 0
    for thread in (await session.scalars(select(ChatThread).where(_visible_to(user)))).all():
        role = role_in(thread, user)
        total += thread.guest_unread if role == "guest" else thread.staff_unread
    return total


async def messages(
    session: AsyncSession, user: CurrentUser, thread_id: int, after_id: int = 0, limit: int = 100
) -> list[ChatMessage]:
    await get_thread(session, user, thread_id)
    query = (
        select(ChatMessage)
        .where(ChatMessage.thread_id == thread_id, ChatMessage.id > after_id)
        .order_by(ChatMessage.id.desc())
        .limit(limit)
    )
    return list(reversed((await session.scalars(query)).all()))


async def post(session: AsyncSession, user: CurrentUser, thread_id: int, text: str) -> ChatMessage:
    thread, role = await get_thread(session, user, thread_id)
    message = ChatMessage(thread_id=thread.id, sender_id=user.id, sender_role=role, text=text)
    session.add(message)
    thread.last_message = text[:PREVIEW_LENGTH]
    thread.last_message_at = datetime.now(UTC)
    if role == "guest":
        thread.staff_unread += 1
    else:
        thread.guest_unread += 1
    await session.commit()
    await session.refresh(message)
    await session.refresh(thread)
    await broadcast_message(thread, message)
    return message


async def mark_read(session: AsyncSession, user: CurrentUser, thread_id: int) -> ChatThread:
    thread, role = await get_thread(session, user, thread_id)
    if role == "guest":
        thread.guest_unread = 0
    else:
        thread.staff_unread = 0
    await session.commit()
    await session.refresh(thread)
    await hub.send(
        user.id, {"type": "read", "thread": to_out(thread, role).model_dump(mode="json")}
    )
    return thread


async def broadcast_message(thread: ChatThread, message: ChatMessage) -> None:
    """Новое сообщение — гостю, владельцу отеля и администраторам, кто онлайн."""
    body = ChatMessageOut.model_validate(message).model_dump(mode="json")
    recipients: dict[int, str] = {thread.guest_id: "guest"}
    if thread.owner_id is not None:
        recipients.setdefault(thread.owner_id, "staff")
    for admin_id in hub.admins():
        recipients.setdefault(admin_id, "staff")
    await asyncio.gather(
        *(
            hub.send(
                user_id,
                {
                    "type": "message",
                    "message": body,
                    "thread": to_out(thread, role).model_dump(mode="json"),
                },
            )
            for user_id, role in recipients.items()
        )
    )
