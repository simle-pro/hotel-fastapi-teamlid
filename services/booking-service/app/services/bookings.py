"""Оркестрация бронирования: User Service → Hotel Service → своя БД.

Создание брони — маленькая сага:
  1. проверить пользователя (User Service);
  2. получить цену и остаток номера на даты (Hotel Service);
  3. сохранить бронь в статусе pending с уникальным booking_key;
  4. атомарно занять номер в Hotel Service (PATCH availability, delta=-1);
  5. перевести бронь в confirmed.

Если шаг 4 не удался однозначно (409/404) — запись удаляется, номер не занят.
Если Hotel Service недоступен — неизвестно, занят ли номер: пробуем вернуть его (delta=+1).
Если и это не удалось, бронь остаётся pending, и фоновая задача reconcile_pending
вернёт номер позже.
"""

import logging
import uuid
from datetime import UTC, date, datetime, timedelta
from decimal import ROUND_HALF_UP, Decimal

from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker

from app.core.config import settings
from app.core.errors import (
    AppError,
    BookingAlreadyCancelled,
    BookingCannotBeCancelled,
    BookingCannotBeChanged,
    BookingNotFound,
    IdempotencyKeyConflict,
    PromoCodeAlreadyUsed,
    RoomNotAvailable,
    ServiceUnavailable,
)
from app.core.security import CurrentUser
from app.models.booking import Booking, BookingStatus
from app.schemas.booking import BookingCreate, BookingDates
from app.services import clients, loyalty, promos

logger = logging.getLogger(__name__)


def apply_discount(booking: Booking, price_per_night: Decimal, nights: int) -> None:
    """Цена без скидки → скидка по промокоду и уровню бонусов (вместе не больше 50%)."""
    base = price_per_night * nights
    percent = min(loyalty.MAX_TOTAL_PERCENT, booking.promo_percent + booking.loyalty_percent)
    discount = (base * percent / Decimal(100)).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)
    booking.base_price = base
    booking.discount = discount
    booking.total_price = base - discount


async def _find_by_key(session: AsyncSession, key: str) -> Booking | None:
    return await session.scalar(select(Booking).where(Booking.booking_key == key))


def _same_request(booking: Booking, user: CurrentUser, data: BookingCreate) -> bool:
    return (
        booking.user_id == user.id
        and booking.room_id == data.room_id
        and booking.check_in == data.check_in
        and booking.check_out == data.check_out
    )


async def create_booking(
    session: AsyncSession,
    user: CurrentUser,
    data: BookingCreate,
    idempotency_key: uuid.UUID | None = None,
) -> tuple[Booking, bool]:
    """Возвращает (бронь, создана_ли_новая). Повтор с тем же Idempotency-Key отдаёт ту же бронь."""
    key = str(idempotency_key or uuid.uuid4())

    if idempotency_key is not None:
        existing = await _find_by_key(session, key)
        if existing is not None:
            if not _same_request(existing, user, data):
                raise IdempotencyKeyConflict()
            return existing, False

    # 1–2. Проверки в других сервисах. Пользователь — тот, чей токен (user_id не из тела запроса).
    guest = await clients.get_user(user.id, user.token)
    room = await clients.get_room(data.room_id, data.check_in, data.check_out)
    if room.available_rooms < 1:
        raise RoomNotAvailable()
    promo = await promos.find_usable(session, data.promo_code, user.id) if data.promo_code else None
    level = (await loyalty.for_user(session, user.id)).level

    # 3. Запись pending фиксируется ДО обращения к Hotel Service, чтобы ключ не потерялся
    #    при падении процесса: по нему фоновая задача сможет вернуть номер.
    nights = data.nights
    booking = Booking(
        user_id=user.id,
        room_id=room.id,
        check_in=data.check_in,
        check_out=data.check_out,
        nights=nights,
        total_price=room.price_per_night * nights,
        promo_code=promo.code if promo else None,
        promo_percent=promo.percent if promo else 0,
        loyalty_percent=level.discount_percent,
        status=BookingStatus.PENDING.value,
        booking_key=key,
        hotel_id=room.hotel_id,
        hotel_name=room.hotel_name,
        room_type=room.room_type,
        price_per_night=room.price_per_night,
        currency=room.currency,
        guest_email=guest.email,
    )
    apply_discount(booking, room.price_per_night, nights)
    session.add(booking)
    try:
        await session.commit()
    except IntegrityError:
        # Параллельный запрос с тем же Idempotency-Key успел раньше
        # или другой запрос этого гостя уже занял тот же промокод.
        await session.rollback()
        existing = await _find_by_key(session, key)
        if (
            existing is None
            and promo is not None
            and await promos.used_by(session, promo.code, user.id)
        ):
            raise PromoCodeAlreadyUsed() from None
        if existing is None or not _same_request(existing, user, data):
            raise IdempotencyKeyConflict() from None
        return existing, False

    # 4. Атомарно занимаем номер (защита от овербукинга на стороне Hotel Service).
    try:
        await clients.reserve_room(room.id, key, data.check_in, data.check_out, user.id)
    except ServiceUnavailable:
        await _compensate(session, booking)
        raise
    except AppError:
        # Однозначный отказ (нет мест, номер удалён, ошибка Hotel Service): номер не занят.
        await session.delete(booking)
        await session.commit()
        raise

    # 5. Подтверждаем (и засчитываем использование промокода).
    booking.status = BookingStatus.CONFIRMED.value
    if promo is not None:
        await promos.mark_used(session, promo.id)
    await session.commit()
    await session.refresh(booking)
    logger.info("Бронь %s подтверждена (room=%s, user=%s)", booking.id, room.id, user.id)
    return booking, True


async def _compensate(session: AsyncSession, booking: Booking) -> None:
    """Hotel Service не ответил на занятие номера: пробуем отпустить номер по тому же ключу."""
    try:
        await clients.release_room(
            booking.room_id, booking.hold_key, booking.check_in, booking.check_out
        )
    except AppError:
        logger.warning("Бронь %s оставлена в pending: номер вернёт фоновая задача", booking.id)
        return
    await session.delete(booking)
    await session.commit()


async def list_bookings(
    session: AsyncSession,
    user: CurrentUser,
    status: str | None = None,
    limit: int = 50,
    offset: int = 0,
) -> list[Booking]:
    query = select(Booking).where(Booking.user_id == user.id)
    if status:
        query = query.where(Booking.status == status)
    query = query.order_by(Booking.created_at.desc(), Booking.id.desc()).limit(limit).offset(offset)
    return list((await session.scalars(query)).all())


async def get_booking(
    session: AsyncSession, user: CurrentUser, booking_id: int, lock: bool = False
) -> Booking:
    booking = await session.get(Booking, booking_id, with_for_update=lock)
    # Чужую бронь не показываем вовсе (404, а не 403), чтобы не раскрывать, что она существует.
    if booking is None or (booking.user_id != user.id and not user.is_admin):
        raise BookingNotFound()
    return booking


async def cancel_booking(
    session: AsyncSession, user: CurrentUser, booking_id: int, reason: str | None = None
) -> Booking:
    booking = await get_booking(session, user, booking_id, lock=True)
    if booking.status == BookingStatus.CANCELLED.value:
        raise BookingAlreadyCancelled()
    if booking.check_in <= date.today() and not user.is_admin:
        raise BookingCannotBeCancelled()

    # Сначала возвращаем номер в Hotel Service. Если он недоступен — бронь не меняется (503),
    # пользователь может повторить отмену: release идемпотентен по booking_key.
    await clients.release_room(
        booking.room_id, booking.hold_key, booking.check_in, booking.check_out
    )
    if booking.promo_code and booking.status == BookingStatus.CONFIRMED.value:
        # Код снова доступен гостю, а использование возвращается в общий лимит.
        await promos.release_use(session, booking.promo_code)
    booking.status = BookingStatus.CANCELLED.value
    booking.cancelled_at = datetime.now(UTC)
    booking.cancel_reason = reason
    await session.commit()
    await session.refresh(booking)
    logger.info("Бронь %s отменена", booking.id)
    return booking


async def reschedule_booking(
    session: AsyncSession, user: CurrentUser, booking_id: int, data: BookingDates
) -> Booking:
    """Перенос дат — тоже маленькая сага, номер всё время за гостем:

    1. занять номер на новые даты под новым ключом (не вышло — старая бронь не меняется);
    2. вернуть номер на старые даты по старому ключу;
    3. сохранить новые даты, цену и ключ.

    Если Hotel Service не ответил на шаге 2 — отпускаем новые даты и отвечаем 503,
    бронь остаётся на старых датах.
    """
    booking = await get_booking(session, user, booking_id, lock=True)
    if booking.status != BookingStatus.CONFIRMED.value:
        raise BookingCannotBeChanged("Изменить можно только подтверждённую бронь")
    if booking.check_in <= date.today() and not user.is_admin:
        raise BookingCannotBeChanged()
    if (data.check_in, data.check_out) == (booking.check_in, booking.check_out):
        return booking

    room = await clients.get_room(booking.room_id, data.check_in, data.check_out)
    if room.available_rooms < 1:
        raise RoomNotAvailable()

    new_key = str(uuid.uuid4())
    try:
        await clients.reserve_room(
            booking.room_id, new_key, data.check_in, data.check_out, booking.user_id
        )
    except ServiceUnavailable:
        # Неизвестно, занят ли номер на новые даты, — пробуем отпустить и отвечаем 503.
        try:
            await clients.release_room(booking.room_id, new_key, data.check_in, data.check_out)
        except AppError:
            logger.error("Перенос брони %s: не удалось отпустить ключ %s", booking.id, new_key)
        raise

    try:
        await clients.release_room(
            booking.room_id, booking.hold_key, booking.check_in, booking.check_out
        )
    except AppError:
        try:
            await clients.release_room(booking.room_id, new_key, data.check_in, data.check_out)
        except AppError:
            logger.error("Перенос брони %s: номер занят дважды (%s)", booking.id, new_key)
        raise

    booking.check_in = data.check_in
    booking.check_out = data.check_out
    booking.nights = data.nights
    booking.price_per_night = room.price_per_night
    apply_discount(booking, room.price_per_night, data.nights)
    booking.currency = room.currency
    booking.room_key = new_key
    booking.rescheduled_at = datetime.now(UTC)
    booking.reminder_sent_at = None
    await session.commit()
    await session.refresh(booking)
    logger.info("Бронь %s перенесена на %s — %s", booking.id, data.check_in, data.check_out)
    return booking


async def due_reminders(session: AsyncSession) -> list[Booking]:
    """Подтверждённые брони с заездом завтра, по которым напоминание ещё не отправлялось."""
    tomorrow = date.today() + timedelta(days=1)
    query = select(Booking).where(
        Booking.status == BookingStatus.CONFIRMED.value,
        Booking.check_in == tomorrow,
        Booking.reminder_sent_at.is_(None),
    )
    return list((await session.scalars(query)).all())


async def reconcile_pending(session_maker: async_sessionmaker) -> int:
    """Снимает «зависшие» pending-брони: возвращает номер в Hotel Service и отменяет бронь.

    Возвращает число обработанных броней. Вызывается фоновой задачей (см. app/main.py).
    """
    border = datetime.now(UTC) - timedelta(seconds=settings.pending_timeout_seconds)
    processed = 0
    async with session_maker() as session:
        query = (
            select(Booking)
            .where(Booking.status == BookingStatus.PENDING.value, Booking.created_at < border)
            .order_by(Booking.id)
            .limit(100)
            .with_for_update(skip_locked=True)
        )
        for booking in (await session.scalars(query)).all():
            try:
                await clients.release_room(
                    booking.room_id, booking.hold_key, booking.check_in, booking.check_out
                )
            except AppError:
                logger.warning("Hotel Service всё ещё недоступен, бронь %s ждёт", booking.id)
                break
            booking.status = BookingStatus.CANCELLED.value
            booking.cancelled_at = datetime.now(UTC)
            processed += 1
        await session.commit()
    return processed
