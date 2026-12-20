from datetime import UTC, date, datetime
from decimal import Decimal
from pathlib import Path

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    Index,
    Numeric,
    String,
    UniqueConstraint,
    event,
    func,
)
from sqlalchemy.engine import make_url
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine
from sqlalchemy.orm import DeclarativeBase, Mapped, mapped_column

from .config import settings


def create_engine(url):
    """Для SQLite: внешние ключи (CASCADE), WAL и BEGIN IMMEDIATE.

    BEGIN IMMEDIATE сразу берёт блокировку на запись, поэтому изменения доступности
    выполняются строго по очереди даже из разных процессов. Это защита от овербукинга
    вместо SELECT ... FOR UPDATE в PostgreSQL.
    """
    parsed = make_url(url)
    if parsed.get_backend_name() != "sqlite":
        return create_async_engine(url, pool_pre_ping=True)
    if parsed.database and parsed.database != ":memory:":
        Path(parsed.database).parent.mkdir(parents=True, exist_ok=True)
    result = create_async_engine(url, connect_args={"timeout": 30})

    @event.listens_for(result.sync_engine, "connect")
    def on_connect(dbapi_connection, record):
        dbapi_connection.isolation_level = None
        cursor = dbapi_connection.cursor()
        cursor.execute("PRAGMA foreign_keys=ON")
        cursor.execute("PRAGMA journal_mode=WAL")
        cursor.execute("PRAGMA busy_timeout=30000")
        cursor.close()

    @event.listens_for(result.sync_engine, "begin")
    def on_begin(connection):
        connection.exec_driver_sql("BEGIN IMMEDIATE")

    return result


engine = create_engine(settings.database_url)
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
    # Средняя оценка гостей (0 — отзывов ещё нет) и число отзывов: пересчитываются при каждом отзыве
    rating: Mapped[Decimal] = mapped_column(Numeric(2, 1), default=Decimal(0))
    description: Mapped[str]
    reviews_count: Mapped[int] = mapped_column(default=0, server_default="0")
    # Кто создал отель (id пользователя User Service): менеджер управляет только своими отелями
    owner_id: Mapped[int | None] = mapped_column(index=True)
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
    # Кто забронировал (передаёт Booking Service): по нему проверяется право оставить отзыв
    user_id: Mapped[int | None] = mapped_column(index=True)


def utcnow():
    return datetime.now(UTC).replace(tzinfo=None)


class Review(Base):
    __tablename__ = "reviews"
    id: Mapped[int] = mapped_column(primary_key=True)
    hotel_id: Mapped[int] = mapped_column(
        ForeignKey("hotels.id", ondelete="CASCADE"), index=True
    )
    user_id: Mapped[int]
    author: Mapped[str] = mapped_column(String(100))
    rating: Mapped[int]
    comment: Mapped[str] = mapped_column(String(2000), default="")
    created_at: Mapped[datetime] = mapped_column(
        DateTime, default=utcnow, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime, default=utcnow, server_default=func.now()
    )
    __table_args__ = (
        UniqueConstraint("hotel_id", "user_id", name="uq_reviews_hotel_user"),
        CheckConstraint("rating BETWEEN 1 AND 5", name="ck_reviews_rating"),
    )
