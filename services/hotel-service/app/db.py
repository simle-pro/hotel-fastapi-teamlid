from datetime import date
from decimal import Decimal

from sqlalchemy import CheckConstraint, ForeignKey, Numeric, String, func, Index
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column

from .config import settings

engine = create_async_engine(settings.database_url, pool_pre_ping=True)
sessions = async_sessionmaker(engine, expire_on_commit=False)


async def session():
    async with sessions() as db:
        yield db


class Base(DeclarativeBase):
    pass


class Hotel(Base):
    __tablename__ = "hotels"
    id: Mapped[int] = mapped_column(primary_key=True)
    name: Mapped[str]
    city: Mapped[str]
    country: Mapped[str]
    address: Mapped[str]
    rating: Mapped[Decimal] = mapped_column(Numeric(2, 1))
    description: Mapped[str]
    __table_args__ = (CheckConstraint("rating BETWEEN 0 AND 5"),)


Index("ix_hotels_city_lower", func.lower(Hotel.city))


class Room(Base):
    __tablename__ = "rooms"
    id: Mapped[int] = mapped_column(primary_key=True)
    hotel_id: Mapped[int] = mapped_column(
        ForeignKey("hotels.id", ondelete="CASCADE"), index=True
    )
    room_type: Mapped[str]
    price_per_night: Mapped[Decimal] = mapped_column(Numeric(10, 2), index=True)
    currency: Mapped[str] = mapped_column(String(3))
    total_rooms: Mapped[int]
    available_rooms: Mapped[int]
    __table_args__ = (
        CheckConstraint("available_rooms BETWEEN 0 AND total_rooms"),
        CheckConstraint("price_per_night >= 0"),
    )


class Occupancy(Base):
    __tablename__ = "room_occupancy"
    room_id: Mapped[int] = mapped_column(
        ForeignKey("rooms.id", ondelete="CASCADE"), primary_key=True
    )
    night: Mapped[date] = mapped_column(primary_key=True)
    occupied: Mapped[int]
    __table_args__ = (CheckConstraint("occupied >= 0"),)


class Stay(Base):
    __tablename__ = "room_stays"
    room_id: Mapped[int] = mapped_column(
        ForeignKey("rooms.id", ondelete="CASCADE"), primary_key=True
    )
    reference: Mapped[str] = mapped_column(String(36), primary_key=True)
    check_in: Mapped[date]
    check_out: Mapped[date]
    cancelled: Mapped[bool]
