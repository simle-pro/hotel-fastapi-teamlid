from datetime import UTC, date, datetime
from decimal import Decimal
from typing import Annotated, Literal

from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    PlainSerializer,
    field_serializer,
    model_validator,
)

from app.core.config import settings

# Деньги хранятся как Decimal, а в JSON отдаются числом (как в контракте: "total_price": 360.00).
Money = Annotated[Decimal, PlainSerializer(lambda v: float(v), return_type=float, when_used="json")]

BookingStatusLiteral = Literal["pending", "confirmed", "cancelled"]


class BookingCreate(BaseModel):
    room_id: int = Field(gt=0, le=2147483647, examples=[10])
    check_in: date = Field(examples=["2030-08-01"])
    check_out: date = Field(examples=["2030-08-04"])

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

    @field_serializer("created_at")
    def serialize_created_at(self, value: datetime) -> str:
        # SQLite в тестах отдаёт naive-время, PostgreSQL — aware. Всегда UTC с суффиксом Z.
        if value.tzinfo is None:
            value = value.replace(tzinfo=UTC)
        return value.astimezone(UTC).isoformat().replace("+00:00", "Z")
