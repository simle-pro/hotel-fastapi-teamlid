"""Промокоды: создаёт администратор, гость вводит при брони и получает скидку в процентах."""

from datetime import date

from sqlalchemy import or_, select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.errors import PromoCodeExists, PromoCodeInvalid, PromoCodeNotFound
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


async def find_usable(session: AsyncSession, code: str) -> PromoCode:
    """Действующий промокод по коду (регистр не важен) или PROMO_CODE_INVALID."""
    normalized = code.strip().upper()
    promo = await session.scalar(select(PromoCode).where(PromoCode.code == normalized, *_usable()))
    if promo is None:
        raise PromoCodeInvalid()
    return promo


async def mark_used(session: AsyncSession, promo_id: int) -> None:
    """+1 использование (в той же транзакции, что и подтверждение брони)."""
    await session.execute(
        update(PromoCode).where(PromoCode.id == promo_id).values(uses=PromoCode.uses + 1)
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
