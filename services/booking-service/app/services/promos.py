"""Промокоды: создаёт администратор, гость вводит при брони и получает скидку в процентах."""

from datetime import date

from sqlalchemy import or_, select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.errors import (
    PromoCodeAlreadyUsed,
    PromoCodeExists,
    PromoCodeInvalid,
    PromoCodeNotFound,
)
from app.models.booking import Booking, BookingStatus
from app.models.extras import PromoCode
from app.schemas.extras import PromoCodeIn, PromoCodeUpdate


def _usable():
    """Условие «код сейчас действует»: активен, не истёк, лимит не исчерпан."""
    return (
        PromoCode.active.is_(True),
        or_(PromoCode.valid_until.is_(None), PromoCode.valid_until >= date.today()),
        or_(PromoCode.max_uses.is_(None), PromoCode.uses < PromoCode.max_uses),
    )


async def list_all(session: AsyncSession) -> list[PromoCode]:
    query = select(PromoCode).order_by(PromoCode.created_at.desc(), PromoCode.id.desc())
    return list((await session.scalars(query)).all())


async def list_public(session: AsyncSession) -> list[PromoCode]:
    query = (
        select(PromoCode)
        .where(PromoCode.is_public.is_(True), *_usable())
        .order_by(PromoCode.percent.desc(), PromoCode.id)
    )
    return list((await session.scalars(query)).all())


async def find_usable(session: AsyncSession, code: str, user_id: int) -> PromoCode:
    """Действующий промокод по коду (регистр не важен), который этот гость ещё не использовал.

    PROMO_CODE_INVALID — кода нет или он не действует; PROMO_CODE_ALREADY_USED — у гостя
    уже есть неотменённая бронь с этим кодом (после отмены код снова доступен).
    """
    normalized = code.strip().upper()
    promo = await session.scalar(select(PromoCode).where(PromoCode.code == normalized, *_usable()))
    if promo is None:
        raise PromoCodeInvalid()
    if await used_by(session, promo.code, user_id):
        raise PromoCodeAlreadyUsed()
    return promo


async def used_by(session: AsyncSession, code: str, user_id: int) -> bool:
    """Есть ли у гостя неотменённая бронь с этим промокодом."""
    query = select(Booking.id).where(
        Booking.user_id == user_id,
        Booking.promo_code == code,
        Booking.status != BookingStatus.CANCELLED.value,
    )
    return await session.scalar(query.limit(1)) is not None


async def mark_used(session: AsyncSession, promo_id: int) -> None:
    """+1 использование (в той же транзакции, что и подтверждение брони)."""
    await session.execute(
        update(PromoCode).where(PromoCode.id == promo_id).values(uses=PromoCode.uses + 1)
    )


async def release_use(session: AsyncSession, code: str) -> None:
    """−1 использование, когда бронь с кодом отменили (в той же транзакции, что и отмена)."""
    await session.execute(
        update(PromoCode)
        .where(PromoCode.code == code, PromoCode.uses > 0)
        .values(uses=PromoCode.uses - 1)
    )


async def create(session: AsyncSession, data: PromoCodeIn) -> PromoCode:
    promo = PromoCode(**data.model_dump())
    session.add(promo)
    try:
        await session.commit()
    except IntegrityError:
        await session.rollback()
        raise PromoCodeExists() from None
    await session.refresh(promo)
    return promo


async def get(session: AsyncSession, promo_id: int) -> PromoCode:
    promo = await session.get(PromoCode, promo_id)
    if promo is None:
        raise PromoCodeNotFound()
    return promo


async def update_code(session: AsyncSession, promo_id: int, data: PromoCodeUpdate) -> PromoCode:
    promo = await get(session, promo_id)
    for field, value in data.model_dump(exclude_unset=True).items():
        setattr(promo, field, value)
    await session.commit()
    await session.refresh(promo)
    return promo


async def delete(session: AsyncSession, promo_id: int) -> None:
    promo = await get(session, promo_id)
    await session.delete(promo)
    await session.commit()
