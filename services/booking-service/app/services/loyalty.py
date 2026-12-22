"""Бонусы за поездки: баллы за каждую подтверждённую бронь и уровни со скидкой.

Баллы: 200 за бронь + 100 за каждую ночь. Уровень даёт постоянную скидку на новые брони
(складывается с промокодом, но вместе не больше MAX_TOTAL_PERCENT).
"""

from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.booking import Booking, BookingStatus
from app.schemas.extras import Loyalty, LoyaltyLevel

POINTS_PER_TRIP = 200
POINTS_PER_NIGHT = 100
MAX_TOTAL_PERCENT = 50

LEVELS = [
    LoyaltyLevel(code="base", name="Новичок", min_points=0, discount_percent=0),
    LoyaltyLevel(code="silver", name="Серебро", min_points=1000, discount_percent=3),
    LoyaltyLevel(code="gold", name="Золото", min_points=3000, discount_percent=7),
]


async def for_user(session: AsyncSession, user_id: int) -> Loyalty:
    trips, nights = (
        await session.execute(
            select(func.count(Booking.id), func.coalesce(func.sum(Booking.nights), 0)).where(
                Booking.user_id == user_id, Booking.status == BookingStatus.CONFIRMED.value
            )
        )
    ).one()
    points = trips * POINTS_PER_TRIP + int(nights) * POINTS_PER_NIGHT
    level = [lvl for lvl in LEVELS if points >= lvl.min_points][-1]
    upper = [lvl for lvl in LEVELS if lvl.min_points > points]
    next_level = upper[0] if upper else None
    return Loyalty(
        points=points,
        trips=trips,
        nights=int(nights),
        level=level,
        next_level=next_level,
        points_to_next=next_level.min_points - points if next_level else 0,
        levels=LEVELS,
    )
