import enum
from datetime import date, datetime
from decimal import Decimal

from sqlalchemy import (
    CheckConstraint,
    Date,
    DateTime,
    Index,
    Numeric,
    String,
    UniqueConstraint,
    func,
    text,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class BookingStatus(enum.StrEnum):
    PENDING = "pending"  # запись создана, номер ещё не подтверждён Hotel Service
    CONFIRMED = "confirmed"
    CANCELLED = "cancelled"


class Booking(Base):
    __tablename__ = "bookings"

    # Поля из ТЗ (раздел 5.3)
    id: Mapped[int] = mapped_column(primary_key=True)
    user_id: Mapped[int] = mapped_column(index=True)
    room_id: Mapped[int] = mapped_column(index=True)
    check_in: Mapped[date] = mapped_column(Date)
    check_out: Mapped[date] = mapped_column(Date)
    nights: Mapped[int]
    total_price: Mapped[Decimal] = mapped_column(Numeric(10, 2))
    status: Mapped[str] = mapped_column(
        String(16), default=BookingStatus.CONFIRMED.value, server_default="confirmed"
    )
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())

    # Дополнительные поля.
    # booking_key — UUID, под которым номер занят в Hotel Service (идемпотентный ключ PATCH).
    booking_key: Mapped[str] = mapped_column(String(36))
    # Снимок данных номера на момент брони: цена не «поедет», если отель её поменяет.
    hotel_id: Mapped[int | None]
    hotel_name: Mapped[str | None] = mapped_column(String(255))
    room_type: Mapped[str | None] = mapped_column(String(64))
    price_per_night: Mapped[Decimal | None] = mapped_column(Numeric(10, 2))
    currency: Mapped[str | None] = mapped_column(String(3))
    # Куда отправлять письма (email из User Service на момент брони).
    guest_email: Mapped[str | None] = mapped_column(String(255))
    cancelled_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    # Причина отмены, которую указал гость (необязательно). Для отмены фоновой задачей — None.
    cancel_reason: Mapped[str | None] = mapped_column(String(255))
    # После переноса дат номер держится в Hotel Service под новым ключом (booking_key остаётся
    # Idempotency-Key создания). None — номер держится под booking_key.
    room_key: Mapped[str | None] = mapped_column(String(36))
    rescheduled_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    # Когда отправлено напоминание «завтра заезд» (None — ещё не отправлялось).
    reminder_sent_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    # Скидки: цена без скидки, сумма скидки и из чего она сложилась (промокод + уровень бонусов).
    base_price: Mapped[Decimal | None] = mapped_column(Numeric(10, 2))
    discount: Mapped[Decimal] = mapped_column(Numeric(10, 2), default=0, server_default="0")
    promo_code: Mapped[str | None] = mapped_column(String(20))
    promo_percent: Mapped[int] = mapped_column(default=0, server_default="0")
    loyalty_percent: Mapped[int] = mapped_column(default=0, server_default="0")

    @property
    def hold_key(self) -> str:
        """Ключ, под которым номер занят в Hotel Service сейчас."""
        return self.room_key or self.booking_key

    __table_args__ = (
        CheckConstraint("check_out > check_in", name="ck_bookings_dates"),
        CheckConstraint("nights > 0", name="ck_bookings_nights"),
        CheckConstraint("total_price >= 0", name="ck_bookings_total_price"),
        CheckConstraint(
            "status IN ('pending', 'confirmed', 'cancelled')", name="ck_bookings_status"
        ),
        UniqueConstraint("booking_key", name="uq_bookings_booking_key"),
        Index("ix_bookings_status_created_at", "status", "created_at"),
        # Один промокод — одна действующая бронь на гостя. Отменённые не считаются,
        # поэтому после отмены код снова доступен. Индекс защищает и от двух
        # одновременных запросов, которые оба прошли проверку в коде.
        Index(
            "uq_bookings_user_promo_active",
            "user_id",
            "promo_code",
            unique=True,
            sqlite_where=text("promo_code IS NOT NULL AND status != 'cancelled'"),
            postgresql_where=text("promo_code IS NOT NULL AND status != 'cancelled'"),
        ),
    )
