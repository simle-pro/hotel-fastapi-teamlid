"""Сводка по броням для администратора."""

from collections import Counter, defaultdict
from datetime import UTC, date, datetime, timedelta
from decimal import Decimal

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.booking import Booking, BookingStatus
from app.schemas.booking import Amount, BookingStats, DayStat, HotelStat, ReasonStat


def _day(value: datetime) -> date:
    if value.tzinfo is None:
        value = value.replace(tzinfo=UTC)
    return value.astimezone(UTC).date()


async def booking_stats(session: AsyncSession) -> BookingStats:
    # Учебный объём данных: считаем в Python, так проще читать и одинаково в SQLite/PostgreSQL.
    rows = list((await session.scalars(select(Booking))).all())
    today = date.today()
    status = Counter(b.status for b in rows)
    active = [b for b in rows if b.status == BookingStatus.CONFIRMED.value]

    revenue: dict[str, Decimal] = defaultdict(Decimal)
    for b in active:
        revenue[b.currency or ""] += b.total_price

    hotels: dict[int | None, HotelStat] = {}
    for b in active:
        stat = hotels.setdefault(
            b.hotel_id,
            HotelStat(hotel_id=b.hotel_id, hotel_name=b.hotel_name, bookings=0, nights=0),
        )
        stat.bookings += 1
        stat.nights += b.nights
    top = sorted(hotels.values(), key=lambda h: (-h.bookings, -h.nights, h.hotel_id or 0))[:5]

    start = today - timedelta(days=29)
    days = {start + timedelta(days=i): [0, 0] for i in range(30)}
    for b in rows:
        created = _day(b.created_at)
        if created in days:
            days[created][0] += 1
        if b.cancelled_at is not None and _day(b.cancelled_at) in days:
            days[_day(b.cancelled_at)][1] += 1

    reasons = Counter(b.cancel_reason for b in rows if b.cancel_reason)
    total = len(rows)
    return BookingStats(
        total=total,
        confirmed=status[BookingStatus.CONFIRMED.value],
        cancelled=status[BookingStatus.CANCELLED.value],
        pending=status[BookingStatus.PENDING.value],
        upcoming=sum(1 for b in active if b.check_out > today),
        nights=sum(b.nights for b in active),
        cancel_rate=round(status[BookingStatus.CANCELLED.value] / total, 3) if total else 0.0,
        revenue=[Amount(currency=c, amount=a) for c, a in sorted(revenue.items())],
        top_hotels=top,
        last_30_days=[DayStat(day=d, bookings=v[0], cancelled=v[1]) for d, v in days.items()],
        cancel_reasons=[ReasonStat(reason=r, count=n) for r, n in reasons.most_common(5)],
    )
