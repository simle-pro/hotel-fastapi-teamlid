import re
from datetime import UTC, date, datetime
from typing import Literal

from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    field_serializer,
    field_validator,
    model_validator,
)

from app.core.config import settings
from app.schemas.booking import Money

CODE_PATTERN = r"^[A-Z0-9][A-Z0-9_-]{2,19}$"


def _utc(value: datetime | None) -> str | None:
    if value is None:
        return None
    if value.tzinfo is None:
        value = value.replace(tzinfo=UTC)
    return value.astimezone(UTC).isoformat().replace("+00:00", "Z")


# ---------- Промокоды ----------


class PromoCodeIn(BaseModel):
    code: str = Field(examples=["SUMMER10"], description="Латиница, цифры, - и _; 3–20 символов")
    percent: int = Field(ge=1, le=90, examples=[10])
    description: str | None = Field(default=None, max_length=255, examples=["Летняя скидка"])
    is_public: bool = Field(default=False, description="Показывать код всем пользователям")
    active: bool = True
    valid_until: date | None = None
    max_uses: int | None = Field(default=None, ge=1)

    @field_validator("code", mode="before")
    @classmethod
    def normalize_code(cls, value: object) -> object:
        return value.strip().upper() if isinstance(value, str) else value

    @field_validator("code")
    @classmethod
    def check_code(cls, value: str) -> str:
        if not re.fullmatch(CODE_PATTERN, value):
            raise ValueError("Код: 3–20 символов, латинские буквы, цифры, - и _")
        return value


class PromoCodeUpdate(BaseModel):
    percent: int | None = Field(default=None, ge=1, le=90)
    description: str | None = Field(default=None, max_length=255)
    is_public: bool | None = None
    active: bool | None = None
    valid_until: date | None = None
    max_uses: int | None = Field(default=None, ge=1)


class PromoCodeOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    code: str
    percent: int
    description: str | None
    is_public: bool
    active: bool
    valid_until: date | None
    max_uses: int | None
    uses: int
    created_at: datetime

    @field_serializer("created_at")
    def ser_created(self, value: datetime) -> str | None:
        return _utc(value)


class PublicPromo(BaseModel):
    """Промокод, который админ разрешил показывать всем."""

    model_config = ConfigDict(from_attributes=True)

    code: str
    percent: int
    description: str | None
    valid_until: date | None


class PromoCheck(BaseModel):
    code: str
    percent: int
    description: str | None


# ---------- Бонусы ----------


class LoyaltyLevel(BaseModel):
    code: Literal["base", "silver", "gold"]
    name: str
    min_points: int
    discount_percent: int


class Loyalty(BaseModel):
    points: int
    trips: int
    nights: int
    level: LoyaltyLevel
    next_level: LoyaltyLevel | None
    points_to_next: int
    levels: list[LoyaltyLevel]


# ---------- Лист ожидания ----------


class WaitlistIn(BaseModel):
    room_id: int = Field(gt=0, le=2147483647)
    check_in: date
    check_out: date

    @model_validator(mode="after")
    def validate_dates(self) -> "WaitlistIn":
        if self.check_out <= self.check_in:
            raise ValueError("Дата выезда должна быть позже даты заезда")
        if self.check_in < date.today():
            raise ValueError("Дата заезда не может быть в прошлом")
        if (self.check_out - self.check_in).days > settings.max_nights:
            raise ValueError(f"Не дольше {settings.max_nights} ночей")
        return self


class WaitlistOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    room_id: int
    hotel_id: int | None
    hotel_name: str | None
    room_type: str | None
    check_in: date
    check_out: date
    status: Literal["waiting", "notified"]
    created_at: datetime
    notified_at: datetime | None

    @field_serializer("created_at", "notified_at")
    def ser_dt(self, value: datetime | None) -> str | None:
        return _utc(value)


# ---------- Чат ----------


class ChatStart(BaseModel):
    hotel_id: int = Field(gt=0, le=2147483647)


class ChatMessageIn(BaseModel):
    text: str = Field(min_length=1, max_length=2000)

    @field_validator("text")
    @classmethod
    def strip_text(cls, value: str) -> str:
        value = value.strip()
        if not value:
            raise ValueError("Пустое сообщение")
        return value


class ChatMessageOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    thread_id: int
    sender_id: int
    sender_role: Literal["guest", "staff"]
    text: str
    created_at: datetime

    @field_serializer("created_at")
    def ser_created(self, value: datetime) -> str | None:
        return _utc(value)


class ChatThreadOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    hotel_id: int
    hotel_name: str
    guest_id: int
    guest_name: str
    owner_id: int | None
    last_message: str | None
    last_message_at: datetime | None
    created_at: datetime
    # Сколько непрочитанных у того, кто запрашивает (заполняется в роуте).
    unread: int = 0
    # Кем запрашивающий является в этой переписке.
    me: Literal["guest", "staff"] = "guest"

    @field_serializer("created_at", "last_message_at")
    def ser_dt(self, value: datetime | None) -> str | None:
        return _utc(value)


class UnreadCount(BaseModel):
    unread: int


__all__ = ["Money"]
