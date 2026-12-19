from contextlib import asynccontextmanager
from datetime import date
from typing import Annotated

import simplejson
from fastapi import Depends, FastAPI, Query, Response, HTTPException, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from sqlalchemy import select, func
from sqlalchemy.ext.asyncio import AsyncSession
from starlette.exceptions import HTTPException as StarletteError

from . import cache
from .config import settings
from .db import engine, session, Hotel, Room, Occupancy
from .inventory import catalog, change_availability, conflict, detail, fetch
from .schemas import (
    Change,
    HotelInput,
    HotelView,
    RoomInput,
    RoomView,
    Search,
    validate_dates,
)
from .security import admin, booking


@asynccontextmanager
async def lifespan(app):
    yield
    if cache.client is not None:
        await cache.client.aclose()
    await engine.dispose()


app = FastAPI(title="Hotel Service", lifespan=lifespan)
DB = Annotated[AsyncSession, Depends(session)]
Admin = [Depends(admin)]


def error(status, code, message):
    return JSONResponse(
        {"error": {"code": code, "message": message, "status": status}},
        status_code=status,
    )


@app.exception_handler(StarletteError)
async def http_error(request: Request, exc: StarletteError):
    codes = {
        401: "UNAUTHORIZED",
        403: "FORBIDDEN",
        409: "AVAILABILITY_CONFLICT",
        422: "VALIDATION_ERROR",
        405: "METHOD_NOT_ALLOWED",
    }
    code = {
        "Требуется Bearer-токен": "NOT_AUTHENTICATED",
        "Срок действия токена истёк": "TOKEN_EXPIRED",
        "Недействительный JWT": "INVALID_TOKEN",
        "Ожидался access-токен": "INVALID_TOKEN",
        "Отель не найден": "HOTEL_NOT_FOUND",
        "Номер не найден": "ROOM_NOT_FOUND",
    }.get(exc.detail)
    return error(
        exc.status_code, code or codes.get(exc.status_code, "HTTP_ERROR"), exc.detail
    )


@app.exception_handler(RequestValidationError)
async def validation_error(request, exc):
    issue = exc.errors()[0]
    return error(
        422, "VALIDATION_ERROR", f"{'.'.join(map(str, issue['loc']))}: {issue['msg']}"
    )


@app.exception_handler(Exception)
async def unexpected_error(request, exc):
    return error(500, "INTERNAL_ERROR", "Внутренняя ошибка сервиса")


async def save(db):
    await db.commit()
    await cache.invalidate()


def json_result(value, status=200):
    return Response(
        simplejson.dumps(value, use_decimal=True),
        status_code=status,
        media_type="application/json",
    )


@app.get("/hotels", response_model=list[RoomView])
async def search(db: DB, filters: Annotated[Search, Query()]):
    version = await cache.generation()
    key = f"hotel:search:{version}:{date.today()}:{filters.model_dump_json()}"
    if version:
        result = await cache.command("get", key)
        if result is not None:
            return Response(result, media_type="application/json")

    query, free = catalog(filters.check_in, filters.check_out)
    query = query.where(free > 0)
    if filters.city:
        query = query.where(func.lower(Hotel.city) == filters.city.lower())
    if filters.min_price is not None:
        query = query.where(Room.price_per_night >= filters.min_price)
    if filters.max_price is not None:
        query = query.where(Room.price_per_night <= filters.max_price)
    query = (
        query.order_by(Room.id)
        .offset((filters.page - 1) * filters.page_size)
        .limit(filters.page_size)
    )
    rows = (await db.execute(query)).mappings()
    response = json_result([dict(row) for row in rows])
    if version:
        await cache.command("set", key, response.body, ex=settings.search_ttl)
    return response


@app.post("/hotels", response_model=HotelView, status_code=201, dependencies=Admin)
async def create_hotel(data: HotelInput, db: DB):
    hotel = Hotel(**data.model_dump())
    db.add(hotel)
    await save(db)
    return hotel


@app.get("/hotels/{id}", response_model=HotelView)
async def get_hotel(id: int, db: DB):
    return await fetch(db, Hotel, id)


@app.put("/hotels/{id}", response_model=HotelView, dependencies=Admin)
async def update_hotel(id: int, data: HotelInput, db: DB):
    hotel = await fetch(db, Hotel, id, lock=True)
    for field, value in data.model_dump().items():
        setattr(hotel, field, value)
    await save(db)
    return hotel


async def ensure_removable(db, ids):
    active = (
        select(Occupancy.room_id)
        .where(
            Occupancy.room_id.in_(ids),
            Occupancy.occupied > 0,
            Occupancy.night >= date.today(),
        )
        .limit(1)
    )
    if await db.scalar(active) is not None:
        raise conflict()


@app.delete("/hotels/{id}", status_code=204, dependencies=Admin)
async def delete_hotel(id: int, db: DB):
    hotel = await fetch(db, Hotel, id, lock=True)
    ids = (
        await db.scalars(
            select(Room.id)
            .where(Room.hotel_id == id)
            .order_by(Room.id)
            .with_for_update()
        )
    ).all()
    await ensure_removable(db, ids)
    await db.delete(hotel)
    await save(db)


@app.get("/hotels/{id}/rooms", response_model=list[RoomView])
async def list_rooms(id: int, db: DB):
    await fetch(db, Hotel, id)
    query, _ = catalog()
    rows = (
        await db.execute(query.where(Room.hotel_id == id).order_by(Room.id))
    ).mappings()
    return json_result([dict(row) for row in rows])


@app.post(
    "/hotels/{id}/rooms", response_model=RoomView, status_code=201, dependencies=Admin
)
async def create_room(id: int, data: RoomInput, db: DB):
    await fetch(db, Hotel, id, lock=True)
    room = Room(hotel_id=id, **data.model_dump())
    db.add(room)
    await db.flush()
    result = await detail(db, room.id)
    await save(db)
    return json_result(result, 201)


@app.get("/rooms/{id}", response_model=RoomView)
async def get_room(
    id: int, db: DB, check_in: date | None = None, check_out: date | None = None
):
    try:
        validate_dates(check_in, check_out)
    except ValueError as exc:
        raise HTTPException(422, str(exc))
    return json_result(await detail(db, id, check_in, check_out))


@app.put("/rooms/{id}", response_model=RoomView, dependencies=Admin)
async def update_room(id: int, data: RoomInput, db: DB):
    room = await fetch(db, Room, id, lock=True)
    peak = await db.scalar(
        select(func.max(Occupancy.occupied)).where(
            Occupancy.room_id == id, Occupancy.night >= date.today()
        )
    )
    if (peak or 0) > data.available_rooms:
        raise conflict()
    for field, value in data.model_dump().items():
        setattr(room, field, value)
    result = await detail(db, id)
    await save(db)
    return json_result(result)


@app.delete("/rooms/{id}", status_code=204, dependencies=Admin)
async def delete_room(id: int, db: DB):
    room = await fetch(db, Room, id, lock=True)
    await ensure_removable(db, [id])
    await db.delete(room)
    await save(db)


@app.patch(
    "/rooms/{id}/availability", response_model=RoomView, dependencies=[Depends(booking)]
)
async def availability(id: int, data: Change, db: DB):
    await change_availability(db, id, data)
    result = await detail(db, id, data.check_in, data.check_out)
    await save(db)
    return json_result(result)
