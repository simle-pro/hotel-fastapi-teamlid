import asyncio
from decimal import Decimal

from sqlalchemy import select, text

from . import cache
from .db import Hotel, Room, engine, sessions


async def seed():
    async with sessions() as db:
        await db.execute(text("SELECT pg_advisory_xact_lock(5002)"))
        for name, city, address, price in [
            ("Pamir Garden", "Dushanbe", "Rudaki 12", "120.00"),
            ("Syr Darya Inn", "Khujand", "Somoni 8", "75.50"),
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
                    rating=Decimal("4.5"),
                    description="",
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
