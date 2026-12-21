import uuid
from typing import Annotated

from fastapi import APIRouter, BackgroundTasks, Body, Header, Query, Response, status

from app.api.deps import CurrentUserDep, SessionDep
from app.core.errors import ErrorResponse
from app.schemas.booking import BookingCancel, BookingCreate, BookingOut, BookingStatusLiteral
from app.services import bookings as service
from app.services.email import BookingEmail, send_booking_email

router = APIRouter(prefix="/bookings", tags=["bookings"])


def _errors(*codes: int) -> dict:
    descriptions = {
        401: "Нет токена, токен недействителен или истёк",
        404: "Бронирование, пользователь или номер не найдены",
        409: "Нет свободных номеров / бронь уже отменена / нельзя отменить",
        422: "Ошибка валидации",
        502: "Другой сервис ответил некорректно",
        503: "User Service или Hotel Service недоступен",
    }
    return {c: {"model": ErrorResponse, "description": descriptions[c]} for c in codes}


@router.post(
    "",
    response_model=BookingOut,
    status_code=status.HTTP_201_CREATED,
    summary="Создать бронирование",
    responses={200: {"model": BookingOut, "description": "Повтор с тем же Idempotency-Key"}}
    | _errors(401, 404, 409, 422, 502, 503),
)
async def create_booking(
    data: BookingCreate,
    user: CurrentUserDep,
    session: SessionDep,
    background: BackgroundTasks,
    response: Response,
    idempotency_key: Annotated[
        uuid.UUID | None,
        Header(
            description="UUID запроса. Повтор с тем же ключом не создаст вторую бронь — "
            "вернётся уже созданная (200)."
        ),
    ] = None,
):
    booking, created = await service.create_booking(session, user, data, idempotency_key)
    if created:
        background.add_task(send_booking_email, BookingEmail.from_booking(booking), "confirmed")
    else:
        response.status_code = status.HTTP_200_OK
    return booking


@router.get("", response_model=list[BookingOut], summary="Брони текущего пользователя",
            responses=_errors(401))  # fmt: skip
async def list_bookings(
    user: CurrentUserDep,
    session: SessionDep,
    status_filter: Annotated[BookingStatusLiteral | None, Query(alias="status")] = None,
    limit: Annotated[int, Query(ge=1, le=100)] = 50,
    offset: Annotated[int, Query(ge=0)] = 0,
):
    return await service.list_bookings(session, user, status_filter, limit, offset)


@router.get("/{booking_id}", response_model=BookingOut, summary="Детали бронирования",
            responses=_errors(401, 404))  # fmt: skip
async def get_booking(booking_id: int, user: CurrentUserDep, session: SessionDep):
    return await service.get_booking(session, user, booking_id)


async def _cancel(booking_id, user, session, background, reason: str | None):
    booking = await service.cancel_booking(session, user, booking_id, reason)
    background.add_task(send_booking_email, BookingEmail.from_booking(booking), "cancelled")
    return booking


@router.delete(
    "/{booking_id}",
    response_model=BookingOut,
    summary="Отменить бронирование (номер возвращается в доступные)",
    responses=_errors(401, 404, 409, 502, 503),
)
async def cancel_booking(
    booking_id: int, user: CurrentUserDep, session: SessionDep, background: BackgroundTasks
):
    return await _cancel(booking_id, user, session, background, None)


@router.post(
    "/{booking_id}/cancel",
    response_model=BookingOut,
    summary="Отменить бронирование с указанием причины",
    description="То же, что DELETE, но можно передать причину отмены — она сохранится в брони "
    "и попадёт в письмо гостю.",
    responses=_errors(401, 404, 409, 422, 502, 503),
)
async def cancel_booking_with_reason(
    booking_id: int,
    user: CurrentUserDep,
    session: SessionDep,
    background: BackgroundTasks,
    data: Annotated[BookingCancel | None, Body()] = None,
):
    return await _cancel(booking_id, user, session, background, data.reason if data else None)
