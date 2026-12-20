from datetime import date, timedelta

from sqlalchemy import func, select

from .db import Hotel, Occupancy, Room, Stay
from .errors import ServiceError


def conflict():
    return ServiceError(
        409,
        "AVAILABILITY_CONFLICT",
        "Изменение конфликтует с доступностью или состоянием брони",
    )


async def fetch(db, model, pk, lock=False):
    row = await db.get(model, pk, with_for_update=lock)
    if row is None:
        if model is Hotel:
            raise ServiceError(404, "HOTEL_NOT_FOUND", "Отель не найден")
        raise ServiceError(404, "ROOM_NOT_FOUND", "Номер не найден")
    return row


def catalog(start=None, end=None):
    start = start or date.today()
    peak = (
        select(func.max(Occupancy.occupied))
        .where(
            Occupancy.room_id == Room.id,
            Occupancy.night >= start,
            Occupancy.night < end if end else Occupancy.night == start,
        )
        .correlate(Room)
        .scalar_subquery()
    )
    free = Room.available_rooms - func.coalesce(peak, 0)
    rows = select(
        Room.id,
        Room.hotel_id,
        Hotel.name.label("hotel_name"),
        Hotel.city,
        Room.room_type,
        Room.price_per_night,
        Room.currency,
        free.label("available_rooms"),
    ).join(Hotel)
    return rows, free


async def detail(db, room_id, start=None, end=None):
    query, _ = catalog(start, end)
    row = (await db.execute(query.where(Room.id == room_id))).mappings().one_or_none()
    if row is None:
        raise ServiceError(404, "ROOM_NOT_FOUND", "Номер не найден")
    return dict(row)


async def change_availability(db, room_id, change):
    room = await fetch(db, Room, room_id, lock=True)
    key = str(change.booking_key)
    stay = await db.get(Stay, (room_id, key))
    if stay:
        if (stay.check_in, stay.check_out) != (change.check_in, change.check_out):
            raise conflict()
        if change.delta == -1 and stay.cancelled:
            raise conflict()
        if stay.cancelled or change.delta == -1:
            return
        stay.cancelled = True
    elif change.delta == 1:
        raise conflict()
    else:
        db.add(
            Stay(
                room_id=room_id,
                reference=key,
                check_in=change.check_in,
                check_out=change.check_out,
                cancelled=False,
                user_id=change.user_id,
            )
        )

    rows = await db.scalars(
        select(Occupancy).where(
            Occupancy.room_id == room_id,
            Occupancy.night >= change.check_in,
            Occupancy.night < change.check_out,
        )
    )
    counts = {row.night: row for row in rows}
    night = change.check_in
    while night < change.check_out:
        row = counts.get(night)
        if row is None:
            row = Occupancy(room_id=room_id, night=night, occupied=0)
            db.add(row)
        row.occupied -= change.delta
        if not 0 <= row.occupied <= room.available_rooms:
            raise conflict()
        night += timedelta(days=1)
    await db.flush()
