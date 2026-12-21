import json
from datetime import date, timedelta

import httpx
import pytest
from sqlalchemy import func, select

from app.models.booking import Booking
from tests.conftest import (
    AVAIL_URL,
    CHECK_IN,
    CHECK_OUT,
    ROOM_RE,
    USER_RE,
    assert_error,
    auth,
    booking_body,
    room_json,
    user_json,
)

CONTRACT_FIELDS = {
    "id", "user_id", "room_id", "check_in", "check_out",
    "nights", "total_price", "status", "created_at",
}  # fmt: skip


async def count_bookings(session_maker) -> int:
    async with session_maker() as session:
        return await session.scalar(select(func.count()).select_from(Booking))


# ---------- создание: основной сценарий ----------


async def test_create_booking_success(client, httpx_mock, mock_happy_path, sent_emails):
    mock_happy_path()
    resp = await client.post("/bookings", json=booking_body(), headers=auth())
    assert resp.status_code == 201, resp.text
    data = resp.json()

    assert CONTRACT_FIELDS <= set(data)
    assert data["user_id"] == 1
    assert data["room_id"] == 10
    assert data["check_in"] == CHECK_IN.isoformat()
    assert data["check_out"] == CHECK_OUT.isoformat()
    assert data["nights"] == 3
    assert data["total_price"] == 360.0
    assert isinstance(data["total_price"], float)
    assert data["status"] == "confirmed"
    assert data["created_at"].endswith("Z")
    assert data["hotel_name"] == "Hyatt Regency Dushanbe"
    assert data["currency"] == "USD"
    assert "guest_email" not in data and "booking_key" not in data

    # Токен пользователя проброшен в User Service, сервисный токен — в Hotel Service.
    user_req = httpx_mock.get_request(method="GET", url=USER_RE())
    assert user_req.headers["authorization"].startswith("Bearer ey")
    patch = httpx_mock.get_request(method="PATCH", url=AVAIL_URL())
    assert patch.headers["authorization"] == "Bearer booking-service-test-token"
    body = json.loads(patch.content)
    assert body["delta"] == -1
    assert body["check_in"] == CHECK_IN.isoformat()
    assert len(body["booking_key"]) == 36

    # Письмо-подтверждение поставлено в отправку.
    assert len(sent_emails) == 1
    email, kind = sent_emails[0]
    assert kind == "confirmed"
    assert email.to == "user1@example.com"
    assert email.total_price == 360


async def test_decimal_price_is_exact(client, mock_happy_path):
    mock_happy_path(price=75.1)
    resp = await client.post("/bookings", json=booking_body(), headers=auth())
    assert resp.status_code == 201
    assert resp.json()["total_price"] == 225.3  # а не 225.29999…


# ---------- создание: ошибки ----------


async def test_user_not_found(client, httpx_mock, session_maker):
    httpx_mock.add_response(
        method="GET",
        url=USER_RE(),
        status_code=404,
        json={"error": {"code": "USER_NOT_FOUND", "message": "нет", "status": 404}},
    )
    resp = await client.post("/bookings", json=booking_body(), headers=auth())
    assert_error(resp, 404, "USER_NOT_FOUND")
    assert await count_bookings(session_maker) == 0


async def test_room_not_found(client, httpx_mock, session_maker):
    httpx_mock.add_response(method="GET", url=USER_RE(), json=user_json())
    httpx_mock.add_response(
        method="GET",
        url=ROOM_RE(),
        status_code=404,
        json={"error": {"code": "ROOM_NOT_FOUND", "message": "нет", "status": 404}},
    )
    resp = await client.post("/bookings", json=booking_body(), headers=auth())
    assert_error(resp, 404, "ROOM_NOT_FOUND")
    assert await count_bookings(session_maker) == 0


async def test_no_available_rooms(client, httpx_mock, session_maker):
    httpx_mock.add_response(method="GET", url=USER_RE(), json=user_json())
    httpx_mock.add_response(method="GET", url=ROOM_RE(), json=room_json(available=0))
    resp = await client.post("/bookings", json=booking_body(), headers=auth())
    assert_error(resp, 409, "ROOM_NOT_AVAILABLE")
    assert await count_bookings(session_maker) == 0


async def test_last_room_taken_concurrently(client, httpx_mock, session_maker):
    """GET показал 1 номер, но параллельная бронь успела раньше: Hotel Service вернул 409."""
    httpx_mock.add_response(method="GET", url=USER_RE(), json=user_json())
    httpx_mock.add_response(method="GET", url=ROOM_RE(), json=room_json(available=1))
    httpx_mock.add_response(
        method="PATCH",
        url=AVAIL_URL(),
        status_code=409,
        json={"error": {"code": "AVAILABILITY_CONFLICT", "message": "x", "status": 409}},
    )
    resp = await client.post("/bookings", json=booking_body(), headers=auth())
    assert_error(resp, 409, "ROOM_NOT_AVAILABLE")
    assert await count_bookings(session_maker) == 0


async def test_hotel_service_down(client, httpx_mock, session_maker):
    httpx_mock.add_response(method="GET", url=USER_RE(), json=user_json())
    httpx_mock.add_exception(httpx.ConnectError("refused"), url=ROOM_RE(), is_reusable=True)
    resp = await client.post("/bookings", json=booking_body(), headers=auth())
    assert_error(resp, 503, "HOTEL_SERVICE_UNAVAILABLE")
    assert len(httpx_mock.get_requests(url=ROOM_RE())) == 3  # HTTP_RETRIES
    assert await count_bookings(session_maker) == 0


async def test_user_service_down(client, httpx_mock):
    httpx_mock.add_exception(httpx.ReadTimeout("slow"), url=USER_RE(), is_reusable=True)
    resp = await client.post("/bookings", json=booking_body(), headers=auth())
    assert_error(resp, 503, "USER_SERVICE_UNAVAILABLE")


async def test_hotel_service_500_is_502(client, httpx_mock):
    httpx_mock.add_response(method="GET", url=USER_RE(), json=user_json())
    httpx_mock.add_response(method="GET", url=ROOM_RE(), status_code=500, text="boom")
    resp = await client.post("/bookings", json=booking_body(), headers=auth())
    assert_error(resp, 502, "HOTEL_SERVICE_ERROR")


async def test_transient_failure_is_retried(client, httpx_mock):
    httpx_mock.add_response(method="GET", url=USER_RE(), json=user_json())
    httpx_mock.add_exception(httpx.ConnectError("blip"), url=ROOM_RE())
    httpx_mock.add_response(method="GET", url=ROOM_RE(), status_code=503)
    httpx_mock.add_response(method="GET", url=ROOM_RE(), json=room_json())
    httpx_mock.add_exception(httpx.ReadTimeout("slow"), method="PATCH", url=AVAIL_URL())
    httpx_mock.add_response(method="PATCH", url=AVAIL_URL(), json=room_json(available=3))
    resp = await client.post("/bookings", json=booking_body(), headers=auth())
    assert resp.status_code == 201, resp.text
    patches = httpx_mock.get_requests(method="PATCH")
    # Повтор PATCH идёт с тем же booking_key — Hotel Service не спишет место дважды.
    assert len({json.loads(r.content)["booking_key"] for r in patches}) == 1


async def test_reserve_timeout_is_compensated(client, httpx_mock, session_maker):
    """Hotel Service не ответил на занятие: номер возвращается (delta=+1), брони нет."""
    httpx_mock.add_response(method="GET", url=USER_RE(), json=user_json())
    httpx_mock.add_response(method="GET", url=ROOM_RE(), json=room_json())

    def patch_callback(request: httpx.Request):
        if json.loads(request.content)["delta"] == -1:
            raise httpx.ReadTimeout("slow", request=request)
        return httpx.Response(200, json=room_json())

    httpx_mock.add_callback(patch_callback, method="PATCH", url=AVAIL_URL(), is_reusable=True)
    resp = await client.post("/bookings", json=booking_body(), headers=auth())
    assert_error(resp, 503, "HOTEL_SERVICE_UNAVAILABLE")
    deltas = [json.loads(r.content)["delta"] for r in httpx_mock.get_requests(method="PATCH")]
    assert deltas == [-1, -1, -1, 1]
    assert await count_bookings(session_maker) == 0


async def test_pending_booking_is_reconciled(client, httpx_mock, session_maker):
    """Hotel Service лёг полностью: бронь остаётся pending, позже фоновая задача её снимает."""
    from app.services.bookings import reconcile_pending

    httpx_mock.add_response(method="GET", url=USER_RE(), json=user_json())
    httpx_mock.add_response(method="GET", url=ROOM_RE(), json=room_json())
    httpx_mock.add_exception(
        httpx.ConnectError("down"), method="PATCH", url=AVAIL_URL(), is_reusable=True
    )
    resp = await client.post("/bookings", json=booking_body(), headers=auth())
    assert_error(resp, 503, "HOTEL_SERVICE_UNAVAILABLE")

    async with session_maker() as session:
        booking = await session.scalar(select(Booking))
        assert booking.status == "pending"
        booking.created_at = booking.created_at - timedelta(hours=1)
        await session.commit()

    # Hotel Service всё ещё лежит — бронь ждёт.
    assert await reconcile_pending(session_maker) == 0

    httpx_mock.reset()
    httpx_mock.add_response(method="PATCH", url=AVAIL_URL(), json=room_json())
    assert await reconcile_pending(session_maker) == 1
    assert json.loads(httpx_mock.get_request(method="PATCH").content)["delta"] == 1
    async with session_maker() as session:
        assert (await session.scalar(select(Booking))).status == "cancelled"


@pytest.mark.parametrize(
    ("check_in", "check_out"),
    [
        (date.today() - timedelta(days=1), date.today() + timedelta(days=2)),  # заезд в прошлом
        (CHECK_IN, CHECK_IN),  # 0 ночей
        (CHECK_OUT, CHECK_IN),  # выезд раньше заезда
        (CHECK_IN, CHECK_IN + timedelta(days=400)),  # слишком долго
    ],
)
async def test_invalid_dates(client, check_in, check_out):
    resp = await client.post(
        "/bookings", json=booking_body(check_in=check_in, check_out=check_out), headers=auth()
    )
    assert_error(resp, 422, "VALIDATION_ERROR")


# ---------- авторизация ----------


async def test_requires_token(client):
    resp = await client.post("/bookings", json=booking_body())
    assert_error(resp, 401, "NOT_AUTHENTICATED")
    assert resp.headers["www-authenticate"] == "Bearer"


async def test_refresh_token_rejected(client):
    resp = await client.get("/bookings", headers=auth(token_type="refresh"))
    assert_error(resp, 401, "INVALID_TOKEN")


async def test_expired_token(client):
    resp = await client.get("/bookings", headers=auth(exp_delta=-10))
    assert_error(resp, 401, "TOKEN_EXPIRED")


async def test_foreign_secret_rejected(client):
    resp = await client.get("/bookings", headers=auth(secret="another-secret-another-secret-32"))
    assert_error(resp, 401, "INVALID_TOKEN")


# ---------- идемпотентность ----------


async def test_idempotency_key(client, httpx_mock, mock_happy_path, sent_emails):
    mock_happy_path()
    key = "5d1f5d1e-4c4b-4d2a-9a43-2f3f3a1b9c11"
    headers = auth() | {"Idempotency-Key": key}
    first = await client.post("/bookings", json=booking_body(), headers=headers)
    second = await client.post("/bookings", json=booking_body(), headers=headers)
    assert first.status_code == 201
    assert second.status_code == 200
    assert first.json()["id"] == second.json()["id"]
    assert len(httpx_mock.get_requests(method="PATCH")) == 1
    assert json.loads(httpx_mock.get_request(method="PATCH").content)["booking_key"] == key
    assert len(sent_emails) == 1

    other = await client.post("/bookings", json=booking_body(room_id=11), headers=headers)
    assert_error(other, 409, "IDEMPOTENCY_KEY_CONFLICT")


# ---------- просмотр ----------


async def test_list_and_get_own_bookings_only(client, mock_happy_path):
    mock_happy_path(user_id=1)
    mine = (await client.post("/bookings", json=booking_body(), headers=auth(user_id=1))).json()
    mock_happy_path(user_id=2)
    theirs = (await client.post("/bookings", json=booking_body(), headers=auth(user_id=2))).json()

    resp = await client.get("/bookings", headers=auth(user_id=1))
    assert resp.status_code == 200
    assert [b["id"] for b in resp.json()] == [mine["id"]]

    assert (await client.get(f"/bookings/{mine['id']}", headers=auth(user_id=1))).json() == mine
    resp = await client.get(f"/bookings/{theirs['id']}", headers=auth(user_id=1))
    assert_error(resp, 404, "BOOKING_NOT_FOUND")

    # Администратор видит любую бронь.
    resp = await client.get(f"/bookings/{theirs['id']}", headers=auth(user_id=9, role="admin"))
    assert resp.status_code == 200

    resp = await client.get("/bookings?status=cancelled", headers=auth(user_id=1))
    assert resp.json() == []


async def test_get_missing_booking(client):
    assert_error(await client.get("/bookings/999", headers=auth()), 404, "BOOKING_NOT_FOUND")


# ---------- отмена ----------


async def test_cancel_booking_returns_room(client, httpx_mock, mock_happy_path, sent_emails):
    mock_happy_path()
    booking = (await client.post("/bookings", json=booking_body(), headers=auth())).json()
    reserve_key = json.loads(httpx_mock.get_request(method="PATCH").content)["booking_key"]

    httpx_mock.add_response(method="PATCH", url=AVAIL_URL(), json=room_json())
    resp = await client.delete(f"/bookings/{booking['id']}", headers=auth())
    assert resp.status_code == 200, resp.text
    assert resp.json()["status"] == "cancelled"

    release = json.loads(httpx_mock.get_requests(method="PATCH")[-1].content)
    assert release["delta"] == 1
    assert release["booking_key"] == reserve_key
    assert [kind for _, kind in sent_emails] == ["confirmed", "cancelled"]

    again = await client.delete(f"/bookings/{booking['id']}", headers=auth())
    assert_error(again, 409, "BOOKING_ALREADY_CANCELLED")


async def test_cancel_foreign_booking(client, mock_happy_path):
    mock_happy_path(user_id=2)
    booking = (await client.post("/bookings", json=booking_body(), headers=auth(user_id=2))).json()
    resp = await client.delete(f"/bookings/{booking['id']}", headers=auth(user_id=1))
    assert_error(resp, 404, "BOOKING_NOT_FOUND")


async def test_cancel_when_hotel_down_keeps_booking(client, httpx_mock, mock_happy_path):
    mock_happy_path()
    booking = (await client.post("/bookings", json=booking_body(), headers=auth())).json()
    httpx_mock.add_exception(
        httpx.ConnectError("down"), method="PATCH", url=AVAIL_URL(), is_reusable=True
    )
    resp = await client.delete(f"/bookings/{booking['id']}", headers=auth())
    assert_error(resp, 503, "HOTEL_SERVICE_UNAVAILABLE")
    resp = await client.get(f"/bookings/{booking['id']}", headers=auth())
    assert resp.json()["status"] == "confirmed"


async def test_cannot_cancel_on_check_in_day(client, mock_happy_path, session_maker):
    mock_happy_path()
    booking = (await client.post("/bookings", json=booking_body(), headers=auth())).json()
    async with session_maker() as session:
        row = await session.get(Booking, booking["id"])
        row.check_in = date.today()
        await session.commit()
    resp = await client.delete(f"/bookings/{booking['id']}", headers=auth())
    assert_error(resp, 409, "BOOKING_CANNOT_BE_CANCELLED")


# ---------- прочее ----------


async def test_health(client):
    assert (await client.get("/health")).json() == {"status": "ok"}


async def test_unknown_route_uses_error_format(client):
    assert_error(await client.get("/nope"), 404, "NOT_FOUND")


async def test_reserve_sends_user_id_to_hotel(client, httpx_mock, mock_happy_path):
    """Hotel Service должен знать, кто бронировал: от этого зависит право оставить отзыв."""
    mock_happy_path(user_id=7)
    resp = await client.post("/bookings", json=booking_body(), headers=auth(user_id=7))
    assert resp.status_code == 201, resp.text
    patch = next(r for r in httpx_mock.get_requests() if str(r.url) == AVAIL_URL())
    body = json.loads(patch.content)
    assert body["user_id"] == 7 and body["delta"] == -1


# ---------- отмена с причиной ----------


async def test_cancel_with_reason(client, httpx_mock, mock_happy_path, sent_emails):
    mock_happy_path()
    booking = (await client.post("/bookings", json=booking_body(), headers=auth())).json()
    assert booking["can_cancel"] is True
    assert booking["cancel_until"] == (CHECK_IN - timedelta(days=1)).isoformat()
    assert booking["cancelled_at"] is None and booking["cancel_reason"] is None

    httpx_mock.add_response(method="PATCH", url=AVAIL_URL(), json=room_json())
    resp = await client.post(
        f"/bookings/{booking['id']}/cancel",
        json={"reason": "  Изменились планы  "},
        headers=auth(),
    )
    assert resp.status_code == 200, resp.text
    data = resp.json()
    assert data["status"] == "cancelled"
    assert data["cancel_reason"] == "Изменились планы"
    assert data["cancelled_at"].endswith("Z")
    assert data["can_cancel"] is False

    # Причина видна в списке и попадает в письмо.
    listed = (await client.get("/bookings", headers=auth())).json()
    assert listed[0]["cancel_reason"] == "Изменились планы"
    email, kind = sent_emails[-1]
    assert kind == "cancelled"
    assert email.cancel_reason == "Изменились планы"

    again = await client.post(f"/bookings/{booking['id']}/cancel", headers=auth())
    assert_error(again, 409, "BOOKING_ALREADY_CANCELLED")


async def test_cancel_without_body_and_blank_reason(client, httpx_mock, mock_happy_path):
    mock_happy_path()
    first = (await client.post("/bookings", json=booking_body(), headers=auth())).json()
    mock_happy_path()
    second = (await client.post("/bookings", json=booking_body(), headers=auth())).json()

    httpx_mock.add_response(method="PATCH", url=AVAIL_URL(), json=room_json(), is_reusable=True)
    resp = await client.post(f"/bookings/{first['id']}/cancel", headers=auth())
    assert resp.status_code == 200, resp.text
    assert resp.json()["cancel_reason"] is None

    resp = await client.post(
        f"/bookings/{second['id']}/cancel", json={"reason": "   "}, headers=auth()
    )
    assert resp.json()["cancel_reason"] is None


async def test_cancel_reason_too_long(client, mock_happy_path):
    mock_happy_path()
    booking = (await client.post("/bookings", json=booking_body(), headers=auth())).json()
    resp = await client.post(
        f"/bookings/{booking['id']}/cancel", json={"reason": "x" * 256}, headers=auth()
    )
    assert resp.status_code == 422


def test_cancel_email_contains_reason():
    from decimal import Decimal

    from app.services.email import BookingEmail, build_message

    data = BookingEmail(
        booking_id=7, to="a@b.c", hotel_name="H", room_type="double",
        check_in=CHECK_IN, check_out=CHECK_OUT, nights=3,
        total_price=Decimal("360.00"), currency="USD", cancel_reason="Заболел",
    )  # fmt: skip
    text = build_message(data, "cancelled").get_body(("plain",)).get_content()
    assert "Причина отмены: Заболел" in text
    confirmed = build_message(data, "confirmed").get_body(("plain",)).get_content()
    assert "Причина" not in confirmed
