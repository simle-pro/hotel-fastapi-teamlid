import uuid
from typing import Annotated

from fastapi import APIRouter, BackgroundTasks, Body, Header, Query, Response, status
from fastapi.responses import Response as RawResponse

from app.api.deps import CurrentUserDep, SessionDep, SessionMakerDep
from app.core.errors import ErrorResponse, Forbidden
from app.schemas.booking import (
    BookingCancel,
    BookingCreate,
    BookingDates,
    BookingOut,
    BookingStats,
    BookingStatusLiteral,
)
from app.services import bookings as service
from app.services import waitlist
from app.services.email import BookingEmail, send_booking_email
from app.services.stats import booking_stats
from app.services.voucher import build_voucher

router = APIRouter(prefix="/bookings", tags=["bookings"])


def _errors(*codes: int) -> dict:
    descriptions = {
        401: "Нет токена, токен недействителен или истёк",
        404: "Бронирование, пользователь или номер не найдены",
        409: "Нет свободных номеров / бронь уже отменена / нельзя отменить / "
        "промокод уже использован",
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


@router.get(
    "/stats",
    response_model=BookingStats,
    summary="Статистика броней (только admin)",
    responses=_errors(401) | {403: {"model": ErrorResponse, "description": "Не администратор"}},
)
async def stats(user: CurrentUserDep, session: SessionDep):
    if not user.is_admin:
        raise Forbidden("Статистика доступна только администратору")
    return await booking_stats(session)


@router.get("/{booking_id}", response_model=BookingOut, summary="Детали бронирования",
            responses=_errors(401, 404))  # fmt: skip
async def get_booking(booking_id: int, user: CurrentUserDep, session: SessionDep):
    return await service.get_booking(session, user, booking_id)


async def _cancel(booking_id, user, session, background, reason: str | None, session_maker):
    booking = await service.cancel_booking(session, user, booking_id, reason)
    background.add_task(send_booking_email, BookingEmail.from_booking(booking), "cancelled")
    # Номер освободился — пишем тем, кто ждал его в листе ожидания.
    background.add_task(waitlist.notify_free_rooms, session_maker, booking.room_id)
    return booking


@router.delete(
    "/{booking_id}",
    response_model=BookingOut,
    summary="Отменить бронирование (номер возвращается в доступные)",
    responses=_errors(401, 404, 409, 502, 503),
)
async def cancel_booking(
    booking_id: int,
    user: CurrentUserDep,
    session: SessionDep,
    background: BackgroundTasks,
    session_maker: SessionMakerDep,
):
    return await _cancel(booking_id, user, session, background, None, session_maker)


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
    session_maker: SessionMakerDep,
    data: Annotated[BookingCancel | None, Body()] = None,
):
    reason = data.reason if data else None
    return await _cancel(booking_id, user, session, background, reason, session_maker)


@router.post(
    "/{booking_id}/reschedule",
    response_model=BookingOut,
    summary="Перенести даты брони (до дня заезда)",
    description="Номер на новые даты занимается раньше, чем освобождаются старые: "
    "если на новые даты мест нет, бронь не меняется. Цена пересчитывается по текущей.",
    responses=_errors(401, 404, 409, 422, 502, 503),
)
async def reschedule_booking(
    booking_id: int,
    data: BookingDates,
    user: CurrentUserDep,
    session: SessionDep,
    background: BackgroundTasks,
    session_maker: SessionMakerDep,
):
    old = await service.get_booking(session, user, booking_id)
    before = (old.check_in, old.check_out)
    booking = await service.reschedule_booking(session, user, booking_id, data)
    if (booking.check_in, booking.check_out) != before:
        background.add_task(send_booking_email, BookingEmail.from_booking(booking), "rescheduled")
        background.add_task(waitlist.notify_free_rooms, session_maker, booking.room_id)
    return booking


@router.get(
    "/{booking_id}/voucher.pdf",
    response_class=RawResponse,
    summary="PDF-чек брони",
    responses={200: {"content": {"application/pdf": {}}}} | _errors(401, 404),
)
async def voucher(booking_id: int, user: CurrentUserDep, session: SessionDep):
    booking = await service.get_booking(session, user, booking_id)
    return RawResponse(
        build_voucher(booking),
        media_type="application/pdf",
        headers={"Content-Disposition": f'inline; filename="booking-{booking.id}.pdf"'},
    )
