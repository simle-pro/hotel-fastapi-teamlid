import asyncio
from decimal import Decimal

from sqlalchemy import select

from . import cache
from .db import Hotel, Room, engine, sessions


async def seed():
    # Транзакция начинается с BEGIN IMMEDIATE (см. app/db.py), поэтому два одновременных
    # запуска seed выполняются по очереди и не создают дубликатов.
    async with sessions() as db:
        for name, city, address, price, amenities in [
            (
                "Pamir Garden",
                "Dushanbe",
                "Rudaki 12",
                "120.00",
                ["wifi", "parking", "breakfast", "pool", "restaurant", "ac"],
            ),
            (
                "Syr Darya Inn",
                "Khujand",
                "Somoni 8",
                "75.50",
                ["wifi", "breakfast", "pets"],
            ),
        ]:
            hotel = await db.scalar(
                select(Hotel).where(
                    Hotel.name == name, Hotel.city == city, Hotel.address == address
                )
            )
            if hotel is None:
                hotel = Hotel(
                    name=name,
                    city=city,
                    address=address,
                    country="TJ",
                    rating=Decimal(0),
                    description="",
                    amenities=amenities,
                )
                db.add(hotel)
                await db.flush()
                db.add(
                    Room(
                        hotel_id=hotel.id,
                        room_type="standard",
                        price_per_night=Decimal(price),
                        currency="USD",
                        total_rooms=4,
                        available_rooms=4,
                    )
                )
        await cache.commit_catalog(db)
    if cache.client:
        await cache.client.aclose()
    await engine.dispose()


if __name__ == "__main__":
    asyncio.run(seed())
