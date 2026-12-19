from datetime import date
from decimal import Decimal
from typing import Annotated, Literal
from uuid import UUID

from pydantic import (
    BaseModel,
    ConfigDict,
    Field,
    StringConstraints,
    WithJsonSchema,
    model_validator,
)

Text = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1)]
Price = Annotated[Decimal, Field(ge=0, max_digits=10, decimal_places=2)]
Count = Annotated[int, Field(ge=0, le=2147483647)]


class HotelInput(BaseModel):
    name: Text
    city: Text
    country: Text
    address: Text
    description: str = ""
    rating: Decimal = Field(ge=0, le=5, decimal_places=1)


class HotelView(HotelInput):
    model_config = ConfigDict(from_attributes=True)
    id: int


class RoomInput(BaseModel):
    room_type: Text
    price_per_night: Price
    currency: str = Field(pattern=r"^[A-Z]{3}$")
    total_rooms: Count
    available_rooms: Count

    @model_validator(mode="after")
    def capacity(self):
        if self.available_rooms > self.total_rooms:
            raise ValueError("Доступность превышает вместимость")
        return self


class RoomView(BaseModel):
    id: int
    hotel_id: int
    hotel_name: str
    city: str
    room_type: str
    price_per_night: Annotated[
        Price,
        WithJsonSchema({"type": "number", "multipleOf": 0.01}, mode="serialization"),
    ]
    currency: str
    available_rooms: int


def validate_dates(start, end):
    if (start is None) != (end is None):
        raise ValueError("Укажите обе даты")
    if start and not 1 <= (end - start).days <= 366:
        raise ValueError("Продолжительность проживания от 1 до 366 ночей")


class Search(BaseModel):
    city: Text | None = None
    check_in: date | None = None
    check_out: date | None = None
    min_price: Price | None = None
    max_price: Price | None = None
    page: int = Field(default=1, ge=1, le=2147483647)
    page_size: int = Field(default=20, ge=1, le=100)

    @model_validator(mode="after")
    def filters(self):
        validate_dates(self.check_in, self.check_out)
        if (
            self.min_price is not None
            and self.max_price is not None
            and self.min_price > self.max_price
        ):
            raise ValueError("Минимальная цена выше максимальной")
        return self


class Change(BaseModel):
    booking_key: UUID
    delta: Literal[-1, 1]
    check_in: date
    check_out: date

    @model_validator(mode="after")
    def dates(self):
        validate_dates(self.check_in, self.check_out)
        return self
