from datetime import UTC, date, datetime, timedelta
from decimal import Decimal
from typing import Annotated, Literal

from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    PlainSerializer,
    computed_field,
    field_serializer,
    model_validator,
)

from app.core.config import settings

# Деньги хранятся как Decimal, а в JSON отдаются числом (как в контракте: "total_price": 360.00).
Money = Annotated[Decimal, PlainSerializer(lambda v: float(v), return_type=float, when_used="json")]

BookingStatusLiteral = Literal["pending", "confirmed", "cancelled"]


class BookingDates(BaseModel):
    """Новые даты брони (перенос)."""

    check_in: date = Field(examples=["2030-08-01"])
    check_out: date = Field(examples=["2030-08-04"])

    @model_validator(mode="after")
    def validate_dates(self) -> "BookingDates":
        if self.check_out <= self.check_in:
            raise ValueError("Дата выезда должна быть позже даты заезда")
        if self.check_in < date.today():
            raise ValueError("Дата заезда не может быть в прошлом")
        if (self.check_out - self.check_in).days > settings.max_nights:
            raise ValueError(f"Бронирование не может быть дольше {settings.max_nights} ночей")
        return self

    @property
    def nights(self) -> int:
        return (self.check_out - self.check_in).days


class BookingCreate(BaseModel):
    room_id: int = Field(gt=0, le=2147483647, examples=[10])
    check_in: date = Field(examples=["2030-08-01"])
    check_out: date = Field(examples=["2030-08-04"])
    promo_code: str | None = Field(default=None, max_length=20, examples=["SUMMER10"])

    @model_validator(mode="after")
    def validate_dates(self) -> "BookingCreate":
        if self.check_out <= self.check_in:
            raise ValueError("Дата выезда должна быть позже даты заезда")
        if self.check_in < date.today():
            raise ValueError("Дата заезда не может быть в прошлом")
        if (self.check_out - self.check_in).days > settings.max_nights:
            raise ValueError(f"Бронирование не может быть дольше {settings.max_nights} ночей")
        return self

    @property
    def nights(self) -> int:
        return (self.check_out - self.check_in).days


class BookingCancel(BaseModel):
    """Тело запроса отмены: причина необязательна, но помогает отелю."""

    reason: str | None = Field(default=None, max_length=255, examples=["Изменились планы"])

    @model_validator(mode="after")
    def strip_reason(self) -> "BookingCancel":
        if self.reason is not None:
            self.reason = self.reason.strip() or None
        return self


class BookingOut(BaseModel):
    """Контракт 4.3 + дополнительные поля для удобства фронтенда (в конце)."""

    model_config = ConfigDict(from_attributes=True)

    id: int
    user_id: int
    room_id: int
    check_in: date
    check_out: date
    nights: int
    total_price: Money
    status: BookingStatusLiteral
    created_at: datetime

    # Сверх контракта (добавлены, существующие поля не менялись):
    hotel_id: int | None = None
    hotel_name: str | None = None
    room_type: str | None = None
    price_per_night: Money | None = None
    currency: str | None = None
    cancelled_at: datetime | None = None
    cancel_reason: str | None = None
    rescheduled_at: datetime | None = None
    # Скидки: цена без скидки, сумма скидки, промокод и процент за уровень бонусов.
    base_price: Money | None = None
    discount: Money = Decimal("0")
    promo_code: str | None = None
    promo_percent: int = 0
    loyalty_percent: int = 0

    @computed_field  # type: ignore[prop-decorator]
    @property
    def cancel_until(self) -> date:
        """Последний день бесплатной отмены — накануне заезда."""
        return self.check_in - timedelta(days=1)

    @computed_field  # type: ignore[prop-decorator]
    @property
    def can_cancel(self) -> bool:
        """Можно ли отменить бронь сейчас (гостю; администратор может и позже)."""
        return self.status != "cancelled" and self.check_in > date.today()

    @field_serializer("created_at", "cancelled_at", "rescheduled_at")
    def serialize_datetime(self, value: datetime | None) -> str | None:
        # SQLite в тестах отдаёт naive-время, PostgreSQL — aware. Всегда UTC с суффиксом Z.
        if value is None:
            return None
        if value.tzinfo is None:
            value = value.replace(tzinfo=UTC)
        return value.astimezone(UTC).isoformat().replace("+00:00", "Z")


class Amount(BaseModel):
    currency: str
    amount: Money


class HotelStat(BaseModel):
    hotel_id: int | None
    hotel_name: str | None
    bookings: int
    nights: int


class DayStat(BaseModel):
    day: date
    bookings: int
    cancelled: int


class ReasonStat(BaseModel):
    reason: str
    count: int


class BookingStats(BaseModel):
    """Сводка для администратора."""

    total: int
    confirmed: int
    cancelled: int
    pending: int
    upcoming: int
    nights: int
    cancel_rate: float = Field(description="Доля отменённых, 0..1")
    revenue: list[Amount] = Field(description="Сумма подтверждённых броней по валютам")
    top_hotels: list[HotelStat]
    last_30_days: list[DayStat]
    cancel_reasons: list[ReasonStat]
