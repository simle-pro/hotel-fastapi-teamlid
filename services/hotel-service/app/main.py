from contextlib import asynccontextmanager
from datetime import date
from decimal import Decimal
from typing import Annotated

import simplejson
from fastapi import Depends, FastAPI, HTTPException, Query, Request, Response
from fastapi.exceptions import RequestValidationError
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import FileResponse, JSONResponse
from sqlalchemy import func, select
from sqlalchemy.ext.asyncio import AsyncSession
from starlette.exceptions import HTTPException as StarletteError

from . import cache, media
from .config import settings
from .db import Favorite, Hotel, Occupancy, Review, Room, Stay, engine, session, utcnow
from .errors import ServiceError, responses
from .inventory import catalog, change_availability, conflict, detail, fetch
from .schemas import (
    AMENITIES,
    Change,
    HotelInput,
    HotelView,
    MyHotelView,
    ReplyInput,
    ReviewInput,
    ReviewView,
    RoomInput,
    RoomView,
    Search,
    UploadView,
    validate_dates,
)
from .security import Staff, User, booking, ensure_owner


@asynccontextmanager
async def lifespan(app):
    yield
    if cache.client is not None:
        await cache.client.aclose()
    await engine.dispose()


app = FastAPI(title="Hotel Service", lifespan=lifespan, responses=responses(422))
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origins_list,
    allow_methods=["*"],
    allow_headers=["*"],
)
DB = Annotated[AsyncSession, Depends(session)]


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
    version = cache.version.value if cache.client is not None else None
    key = f"hotel:search:{version}:{date.today()}:{filters.model_dump_json()}"
    if version:
        result = await cache.command("get", key)
        if result is not None and cache.version.value == version:
            return Response(result, media_type="application/json")

    query, free = catalog(filters.check_in, filters.check_out)
    query = query.where(free > 0)
    if filters.city:
        query = query.where(func.lower(Hotel.city) == filters.city.lower())
    if filters.min_price is not None:
        query = query.where(Room.price_per_night >= filters.min_price)
    if filters.max_price is not None:
        query = query.where(Room.price_per_night <= filters.max_price)
    for code in {a for a in (filters.amenities or "").split(",") if a}:
        if code not in AMENITIES:
            raise ServiceError(422, "VALIDATION_ERROR", f"Неизвестное удобство: {code}")
        query = query.where(Hotel.amenities_raw.like(f"%,{code},%"))
    order = {
        "price_asc": (Room.price_per_night.asc(), Room.id),
        "price_desc": (Room.price_per_night.desc(), Room.id),
        "rating_desc": (Hotel.rating.desc(), Hotel.reviews_count.desc(), Room.id),
    }.get(filters.sort, (Room.id,))
    query = (
        query.order_by(*order)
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
)
async def create_hotel(data: HotelInput, db: DB, who: Staff):
    """Создать отель может администратор или менеджер; создатель становится владельцем."""
    hotel = Hotel(**data.model_dump(), owner_id=who["user_id"])
    db.add(hotel)
    await cache.commit_catalog(db)
    return hotel


@app.get(
    "/hotels/mine",
    responses=responses(401, 403),
    response_model=list[MyHotelView],
)
async def my_hotels(db: DB, who: Staff):
    """Раздел «Мои отели»: менеджеру — его отели, администратору — все. Вместе с номерами."""
    query = select(Hotel).order_by(Hotel.id)
    if who["role"] != "admin":
        query = query.where(Hotel.owner_id == who["user_id"])
    hotels = (await db.scalars(query)).all()
    rooms = {}
    if hotels:
        found = await db.scalars(
            select(Room)
            .where(Room.hotel_id.in_([h.id for h in hotels]))
            .order_by(Room.id)
        )
        for room in found:
            rooms.setdefault(room.hotel_id, []).append(room)
    return [
        MyHotelView.model_validate(h).model_copy(update={"rooms": rooms.get(h.id, [])})
        for h in hotels
    ]


@app.get("/hotels/{id}", responses=responses(404), response_model=HotelView)
async def get_hotel(id: int, db: DB):
    return await fetch(db, Hotel, id)


@app.put(
    "/hotels/{id}",
    responses=responses(401, 403, 404),
    response_model=HotelView,
)
async def update_hotel(id: int, data: HotelInput, db: DB, who: Staff):
    hotel = await fetch(db, Hotel, id, lock=True)
    ensure_owner(who, hotel)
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
)
async def delete_hotel(id: int, db: DB, who: Staff):
    hotel = await fetch(db, Hotel, id, lock=True)
    ensure_owner(who, hotel)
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
)
async def create_room(id: int, data: RoomInput, db: DB, who: Staff):
    ensure_owner(who, await fetch(db, Hotel, id, lock=True))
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
)
async def update_room(id: int, data: RoomInput, db: DB, who: Staff):
    room = await fetch(db, Room, id, lock=True)
    ensure_owner(who, await fetch(db, Hotel, room.hotel_id))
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
)
async def delete_room(id: int, db: DB, who: Staff):
    room = await fetch(db, Room, id, lock=True)
    ensure_owner(who, await fetch(db, Hotel, room.hotel_id))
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


# ---------- Отзывы и оценки ----------


async def refresh_rating(db, hotel):
    """Пересчитать среднюю оценку и число отзывов отеля (в той же транзакции)."""
    avg, count = (
        await db.execute(
            select(func.avg(Review.rating), func.count(Review.id)).where(
                Review.hotel_id == hotel.id
            )
        )
    ).one()
    hotel.reviews_count = count
    hotel.rating = Decimal(str(round(avg, 1))) if count else Decimal(0)


async def has_booking(db, hotel_id, user_id):
    query = (
        select(Stay.reference)
        .join(Room, Room.id == Stay.room_id)
        .where(
            Room.hotel_id == hotel_id,
            Stay.user_id == user_id,
            Stay.cancelled.is_(False),
        )
        .limit(1)
    )
    return await db.scalar(query) is not None


@app.get(
    "/hotels/{id}/reviews",
    responses=responses(404),
    response_model=list[ReviewView],
)
async def list_reviews(id: int, db: DB):
    await fetch(db, Hotel, id)
    query = (
        select(Review)
        .where(Review.hotel_id == id)
        .order_by(Review.updated_at.desc(), Review.id.desc())
    )
    return (await db.scalars(query)).all()


@app.post(
    "/hotels/{id}/reviews",
    responses=responses(401, 403, 404),
    response_model=ReviewView,
    status_code=201,
)
async def save_review(
    id: int, data: ReviewInput, db: DB, who: User, response: Response
):
    """Оставить или изменить свой отзыв. Разрешено только тем, у кого есть бронь в этом отеле."""
    hotel = await fetch(db, Hotel, id, lock=True)
    if not await has_booking(db, id, who["user_id"]):
        raise ServiceError(
            403,
            "REVIEW_NOT_ALLOWED",
            "Оставить отзыв можно только после бронирования в этом отеле",
        )
    review = await db.scalar(
        select(Review).where(Review.hotel_id == id, Review.user_id == who["user_id"])
    )
    if review is None:
        email = str(who.get("email") or "")
        review = Review(
            hotel_id=id,
            user_id=who["user_id"],
            author=(email.split("@")[0] or f"Гость {who['user_id']}")[:100],
        )
        db.add(review)
    else:
        response.status_code = 200
        review.updated_at = utcnow()
    review.rating = data.rating
    review.comment = data.comment
    await db.flush()
    await refresh_rating(db, hotel)
    await db.commit()
    await db.refresh(review)
    return review


@app.delete(
    "/reviews/{id}",
    responses=responses(401, 403, 404),
    status_code=204,
)
async def delete_review(id: int, db: DB, who: User):
    """Удалить отзыв может его автор или администратор."""
    review = await db.get(Review, id)
    if review is None:
        raise ServiceError(404, "REVIEW_NOT_FOUND", "Отзыв не найден")
    if review.user_id != who["user_id"] and who["role"] != "admin":
        raise ServiceError(403, "FORBIDDEN", "Удалить можно только свой отзыв")
    hotel = await fetch(db, Hotel, review.hotel_id, lock=True)
    await db.delete(review)
    await db.flush()
    await refresh_rating(db, hotel)
    await db.commit()


@app.put(
    "/reviews/{id}/reply",
    responses=responses(401, 403, 404),
    response_model=ReviewView,
)
async def reply_review(id: int, data: ReplyInput, db: DB, who: Staff):
    """Ответить на отзыв может владелец отеля (менеджер) или администратор."""
    review = await db.get(Review, id)
    if review is None:
        raise ServiceError(404, "REVIEW_NOT_FOUND", "Отзыв не найден")
    ensure_owner(who, await fetch(db, Hotel, review.hotel_id))
    review.reply = data.text
    review.reply_at = utcnow()
    await db.commit()
    await db.refresh(review)
    return review


@app.delete(
    "/reviews/{id}/reply",
    responses=responses(401, 403, 404),
    response_model=ReviewView,
)
async def delete_reply(id: int, db: DB, who: Staff):
    review = await db.get(Review, id)
    if review is None:
        raise ServiceError(404, "REVIEW_NOT_FOUND", "Отзыв не найден")
    ensure_owner(who, await fetch(db, Hotel, review.hotel_id))
    review.reply = None
    review.reply_at = None
    await db.commit()
    await db.refresh(review)
    return review


# ---------- Избранное ----------


@app.get("/favorites", responses=responses(401), response_model=list[HotelView])
async def list_favorites(db: DB, who: User):
    """Избранные отели текущего пользователя, последние добавленные — первыми."""
    query = (
        select(Hotel)
        .join(Favorite, Favorite.hotel_id == Hotel.id)
        .where(Favorite.user_id == who["user_id"])
        .order_by(Favorite.created_at.desc(), Hotel.id.desc())
    )
    return (await db.scalars(query)).all()


@app.put(
    "/hotels/{id}/favorite",
    responses=responses(401, 404),
    status_code=204,
)
async def add_favorite(id: int, db: DB, who: User):
    await fetch(db, Hotel, id)
    if await db.get(Favorite, (who["user_id"], id)) is None:
        db.add(Favorite(user_id=who["user_id"], hotel_id=id))
        await db.commit()


@app.delete(
    "/hotels/{id}/favorite",
    responses=responses(401),
    status_code=204,
)
async def remove_favorite(id: int, db: DB, who: User):
    favorite = await db.get(Favorite, (who["user_id"], id))
    if favorite is not None:
        await db.delete(favorite)
        await db.commit()


@app.post(
    "/uploads",
    response_model=UploadView,
    status_code=201,
    responses=responses(401, 403, 413, 415),
    summary="Загрузить фото отеля с диска",
    openapi_extra={
        "requestBody": {
            "required": True,
            "content": {
                t: {"schema": {"type": "string", "format": "binary"}}
                for t in media.MEDIA_TYPES.values()
            },
        }
    },
)
async def upload_photo(request: Request, who: Staff):
    """Тело запроса — сам файл JPEG/PNG/WebP (до 5 МБ). Возвращает ссылку для поля photos."""
    data = await request.body()
    if len(data) > media.MAX_BYTES:
        raise ServiceError(413, "FILE_TOO_LARGE", "Фото больше 5 МБ")
    ext = media.detect(data)
    if ext is None:
        raise ServiceError(415, "UNSUPPORTED_MEDIA", "Нужен файл JPEG, PNG или WebP")
    return {"url": f"/media/{media.save(data, ext)}"}


@app.get("/media/{name}", include_in_schema=False)
async def media_file(name: str):
    path = media.resolve(name)
    if path is None:
        raise ServiceError(404, "NOT_FOUND", "Файл не найден")
    return FileResponse(
        path,
        media_type=media.MEDIA_TYPES[path.suffix[1:]],
        headers={"Cache-Control": "public, max-age=31536000, immutable"},
    )
