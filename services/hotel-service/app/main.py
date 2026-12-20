from contextlib import asynccontextmanager
from datetime import date
from typing import Annotated

import simplejson
from fastapi import Depends, FastAPI, HTTPException, Query, Request, Response
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from starlette.exceptions import HTTPException as StarletteError

from . import cache
from .config import settings
from .db import Hotel, Occupancy, Room, engine, session
from .errors import ServiceError, responses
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
    await cache.listener.close()
    await engine.dispose()


app = FastAPI(title="Hotel Service", lifespan=lifespan, responses=responses(422))
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origins_list,
    allow_methods=["*"],
    allow_headers=["*"],
)
DB = Annotated[AsyncSession, Depends(session)]
Admin = [Depends(admin)]


def error(status, code, message):
    return JSONResponse(
        {"error": {"code": code, "message": message, "status": status}},
        status_code=status,
    )


@app.exception_handler(StarletteError)
async def http_error(request: Request, exc: StarletteError):
    code = {
        400: "BAD_REQUEST",
        401: "NOT_AUTHENTICATED",
        403: "FORBIDDEN",
        404: "NOT_FOUND",
        405: "METHOD_NOT_ALLOWED",
        409: "CONFLICT",
        422: "VALIDATION_ERROR",
    }.get(exc.status_code, "HTTP_ERROR")
    if isinstance(exc, ServiceError):
        code = exc.code
    return error(exc.status_code, code, exc.detail)


@app.exception_handler(RequestValidationError)
async def validation_error(request, exc):
    issue = exc.errors()[0]
    return error(
        422, "VALIDATION_ERROR", f"{'.'.join(map(str, issue['loc']))}: {issue['msg']}"
    )


@app.exception_handler(Exception)
async def unexpected_error(request, exc):
    return error(500, "INTERNAL_ERROR", "Внутренняя ошибка сервиса")


@app.get("/health", tags=["system"])
async def health():
    return {"status": "ok"}


def json_result(value, status=200):
    return Response(
        simplejson.dumps(value, use_decimal=True),
        status_code=status,
        media_type="application/json",
    )


@app.get("/hotels", response_model=list[RoomView])
async def search(db: DB, filters: Annotated[Search, Query()]):
    version = await cache.listener.generation() if cache.client is not None else None
    key = f"hotel:search:{version}:{date.today()}:{filters.model_dump_json()}"
    if version:
        result = await cache.command("get", key)
        if result is not None and cache.listener.is_current(version):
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


@app.post(
    "/hotels",
    responses=responses(401, 403),
    response_model=HotelView,
    status_code=201,
    dependencies=Admin,
)
async def create_hotel(data: HotelInput, db: DB):
    hotel = Hotel(**data.model_dump())
    db.add(hotel)
    await cache.commit_catalog(db)
    return hotel


@app.get("/hotels/{id}", responses=responses(404), response_model=HotelView)
async def get_hotel(id: int, db: DB):
    return await fetch(db, Hotel, id)


@app.put(
    "/hotels/{id}",
    responses=responses(401, 403, 404),
    response_model=HotelView,
    dependencies=Admin,
)
async def update_hotel(id: int, data: HotelInput, db: DB):
    hotel = await fetch(db, Hotel, id, lock=True)
    for field, value in data.model_dump().items():
        setattr(hotel, field, value)
    await cache.commit_catalog(db)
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


@app.delete(
    "/hotels/{id}",
    responses=responses(401, 403, 404, 409),
    status_code=204,
    dependencies=Admin,
)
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
    await cache.commit_catalog(db)


@app.get("/hotels/{id}/rooms", responses=responses(404), response_model=list[RoomView])
async def list_rooms(id: int, db: DB):
    await fetch(db, Hotel, id)
    query, _ = catalog()
    rows = (
        await db.execute(query.where(Room.hotel_id == id).order_by(Room.id))
    ).mappings()
    return json_result([dict(row) for row in rows])


@app.post(
    "/hotels/{id}/rooms",
    responses=responses(401, 403, 404),
    response_model=RoomView,
    status_code=201,
    dependencies=Admin,
)
async def create_room(id: int, data: RoomInput, db: DB):
    await fetch(db, Hotel, id, lock=True)
    room = Room(hotel_id=id, **data.model_dump())
    db.add(room)
    await db.flush()
    result = await detail(db, room.id)
    await cache.commit_catalog(db)
    return json_result(result, 201)


@app.get("/rooms/{id}", responses=responses(404), response_model=RoomView)
async def get_room(
    id: int, db: DB, check_in: date | None = None, check_out: date | None = None
):
    try:
        validate_dates(check_in, check_out)
    except ValueError as exc:
        raise HTTPException(422, str(exc))
    return json_result(await detail(db, id, check_in, check_out))


@app.put(
    "/rooms/{id}",
    responses=responses(401, 403, 404, 409),
    response_model=RoomView,
    dependencies=Admin,
)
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
    await cache.commit_catalog(db)
    return json_result(result)


@app.delete(
    "/rooms/{id}",
    responses=responses(401, 403, 404, 409),
    status_code=204,
    dependencies=Admin,
)
async def delete_room(id: int, db: DB):
    room = await fetch(db, Room, id, lock=True)
    await ensure_removable(db, [id])
    await db.delete(room)
    await cache.commit_catalog(db)


@app.patch(
    "/rooms/{id}/availability",
    responses=responses(401, 403, 404, 409),
    response_model=RoomView,
    dependencies=[Depends(booking)],
)
async def availability(id: int, data: Change, db: DB):
    await change_availability(db, id, data)
    result = await detail(db, id, data.check_in, data.check_out)
    await cache.commit_catalog(db)
    return json_result(result)
