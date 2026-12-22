"""Лист ожидания: гость встаёт в очередь на номер и даты, когда мест нет.

Когда номер освобождается (отмена или перенос брони, либо менеджер добавил номера), гостю
уходит письмо, а запись получает статус notified. Проверка запускается после отмены
и периодически фоновой задачей (app/main.py).
"""

import logging
from datetime import UTC, date, datetime

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from app.core.errors import AppError, RoomNotAvailable, WaitlistConflict, WaitlistNotFound
from app.core.security import CurrentUser
from app.models.extras import WaitlistEntry, WaitlistStatus
from app.schemas.extras import WaitlistIn
from app.services import clients
from app.services.email import WaitlistEmail, send_waitlist_email

logger = logging.getLogger(__name__)


async def join(session: AsyncSession, user: CurrentUser, data: WaitlistIn) -> WaitlistEntry:
    room = await clients.get_room(data.room_id, data.check_in, data.check_out)
    if room.available_rooms > 0:
        raise WaitlistConflict("Номер на эти даты свободен — его можно забронировать сразу")
    duplicate = await session.scalar(
        select(WaitlistEntry).where(
            WaitlistEntry.user_id == user.id,
            WaitlistEntry.room_id == data.room_id,
            WaitlistEntry.check_in == data.check_in,
            WaitlistEntry.check_out == data.check_out,
            WaitlistEntry.status == WaitlistStatus.WAITING.value,
        )
    )
    if duplicate is not None:
        return duplicate
    entry = WaitlistEntry(
        user_id=user.id,
        guest_email=user.email or None,
        room_id=room.id,
        hotel_id=room.hotel_id,
        hotel_name=room.hotel_name,
        room_type=room.room_type,
        check_in=data.check_in,
        check_out=data.check_out,
        status=WaitlistStatus.WAITING.value,
    )
    session.add(entry)
    await session.commit()
    await session.refresh(entry)
    return entry


async def list_mine(session: AsyncSession, user: CurrentUser) -> list[WaitlistEntry]:
    query = (
        select(WaitlistEntry)
        .where(WaitlistEntry.user_id == user.id, WaitlistEntry.check_out > date.today())
        .order_by(WaitlistEntry.created_at.desc(), WaitlistEntry.id.desc())
    )
    return list((await session.scalars(query)).all())


async def leave(session: AsyncSession, user: CurrentUser, entry_id: int) -> None:
    entry = await session.get(WaitlistEntry, entry_id)
    if entry is None or (entry.user_id != user.id and not user.is_admin):
        raise WaitlistNotFound()
    await session.delete(entry)
    await session.commit()


async def notify_free_rooms(session_maker: async_sessionmaker, room_id: int | None = None) -> int:
    """Проверяет ожидающих (по одному номеру или по всем) и пишет тем, для кого место нашлось."""
    notified = 0
    async with session_maker() as session:
        query = select(WaitlistEntry).where(
            WaitlistEntry.status == WaitlistStatus.WAITING.value,
            WaitlistEntry.check_in >= date.today(),
        )
        if room_id is not None:
            query = query.where(WaitlistEntry.room_id == room_id)
        entries = list((await session.scalars(query.order_by(WaitlistEntry.id))).all())
        for entry in entries:
            try:
                room = await clients.get_room(entry.room_id, entry.check_in, entry.check_out)
            except RoomNotAvailable:
                continue
            except AppError as exc:
                logger.warning("Лист ожидания %s: номер не проверить (%s)", entry.id, exc.code)
                continue
            if room.available_rooms < 1:
                continue
            entry.status = WaitlistStatus.NOTIFIED.value
            entry.notified_at = datetime.now(UTC)
            notified += 1
            if entry.guest_email:
                await send_waitlist_email(
                    WaitlistEmail(
                        entry_id=entry.id,
                        to=entry.guest_email,
                        hotel_name=entry.hotel_name or f"Номер #{entry.room_id}",
                        room_type=entry.room_type or "",
                        check_in=entry.check_in,
                        check_out=entry.check_out,
                        hotel_id=entry.hotel_id,
                    )
                )
        await session.commit()
    return notified
