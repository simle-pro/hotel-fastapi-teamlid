"""Промокоды, лист ожидания и чат гостя с менеджером отеля."""

import enum
from datetime import date, datetime

from sqlalchemy import (
    Boolean,
    CheckConstraint,
    Date,
    DateTime,
    ForeignKey,
    Index,
    String,
    Text,
    UniqueConstraint,
    func,
    text,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class PromoCode(Base):
    """Промокод на скидку в процентах. is_public — показывать код всем на сайте и в приложении."""

    __tablename__ = "promo_codes"

    id: Mapped[int] = mapped_column(primary_key=True)
    code: Mapped[str] = mapped_column(String(20), unique=True, index=True)
    percent: Mapped[int]
    description: Mapped[str | None] = mapped_column(String(255))
    is_public: Mapped[bool] = mapped_column(Boolean, default=False, server_default=text("0"))
    active: Mapped[bool] = mapped_column(Boolean, default=True, server_default=text("1"))
    valid_until: Mapped[date | None] = mapped_column(Date)
    max_uses: Mapped[int | None]
    uses: Mapped[int] = mapped_column(default=0, server_default="0")
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())

    __table_args__ = (
        CheckConstraint("percent BETWEEN 1 AND 90", name="ck_promo_percent"),
        CheckConstraint("uses >= 0", name="ck_promo_uses"),
    )


class WaitlistStatus(enum.StrEnum):
    WAITING = "waiting"
    NOTIFIED = "notified"


class WaitlistEntry(Base):
    """Гость ждёт свободный номер на даты: когда номер освободится, придёт письмо."""

    __tablename__ = "waitlist"

    id: Mapped[int] = mapped_column(primary_key=True)
    user_id: Mapped[int] = mapped_column(index=True)
    guest_email: Mapped[str | None] = mapped_column(String(255))
    room_id: Mapped[int] = mapped_column(index=True)
    hotel_id: Mapped[int | None]
    hotel_name: Mapped[str | None] = mapped_column(String(255))
    room_type: Mapped[str | None] = mapped_column(String(64))
    check_in: Mapped[date] = mapped_column(Date)
    check_out: Mapped[date] = mapped_column(Date)
    status: Mapped[str] = mapped_column(String(16), default=WaitlistStatus.WAITING.value)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    notified_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))

    __table_args__ = (
        CheckConstraint("check_out > check_in", name="ck_waitlist_dates"),
        Index("ix_waitlist_room_status", "room_id", "status"),
    )


class ChatThread(Base):
    """Переписка гостя с отелем (с его менеджером). Одна на пару «гость — отель»."""

    __tablename__ = "chat_threads"

    id: Mapped[int] = mapped_column(primary_key=True)
    hotel_id: Mapped[int] = mapped_column(index=True)
    hotel_name: Mapped[str] = mapped_column(String(255))
    owner_id: Mapped[int | None] = mapped_column(index=True)
    guest_id: Mapped[int] = mapped_column(index=True)
    guest_name: Mapped[str] = mapped_column(String(255))
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
    last_message_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True))
    last_message: Mapped[str | None] = mapped_column(String(255))
    guest_unread: Mapped[int] = mapped_column(default=0, server_default="0")
    staff_unread: Mapped[int] = mapped_column(default=0, server_default="0")

    __table_args__ = (UniqueConstraint("hotel_id", "guest_id", name="uq_chat_hotel_guest"),)


class ChatMessage(Base):
    __tablename__ = "chat_messages"

    id: Mapped[int] = mapped_column(primary_key=True)
    thread_id: Mapped[int] = mapped_column(
        ForeignKey("chat_threads.id", ondelete="CASCADE"), index=True
    )
    sender_id: Mapped[int]
    # guest — гость, staff — менеджер отеля или администратор
    sender_role: Mapped[str] = mapped_column(String(8))
    text: Mapped[str] = mapped_column(Text)
    created_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), server_default=func.now())
