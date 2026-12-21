"""Перенос дат, напоминание о заезде, PDF-ваучер, статистика для администратора."""

import json
from datetime import date, timedelta

import httpx

from app import main
from app.models.booking import Booking
from tests.conftest import (
    AVAIL_URL,
    CHECK_IN,
    ROOM_RE,
    assert_error,
    auth,
    booking_body,
    room_json,
)

NEW_IN = CHECK_IN + timedelta(days=20)
NEW_OUT = NEW_IN + timedelta(days=2)
NEW_DATES = {"check_in": NEW_IN.isoformat(), "check_out": NEW_OUT.isoformat()}


async def create(client, mock_happy_path, **kwargs):
    mock_happy_path(**kwargs)
    resp = await client.post("/bookings", json=booking_body(), headers=auth())
    assert resp.status_code == 201, resp.text
    return resp.json()


async def test_reschedule_moves_room_and_recalculates_price(
    client, httpx_mock, mock_happy_path, sent_emails
):
    booking = await create(client, mock_happy_path)
    old_key = json.loads(httpx_mock.get_request(method="PATCH").content)["booking_key"]

    httpx_mock.add_response(method="GET", url=ROOM_RE(), json=room_json(price=150.0))
    httpx_mock.add_response(method="PATCH", url=AVAIL_URL(), json=room_json(), is_reusable=True)
    resp = await client.post(
        f"/bookings/{booking['id']}/reschedule", json=NEW_DATES, headers=auth()
    )
    assert resp.status_code == 200, resp.text
    data = resp.json()
    assert data["check_in"] == NEW_IN.isoformat()
    assert data["nights"] == 2
    assert data["total_price"] == 300.0
    assert data["rescheduled_at"].endswith("Z")

    patches = [json.loads(r.content) for r in httpx_mock.get_requests(method="PATCH")]
    reserve, release = patches[-2], patches[-1]
    assert reserve["delta"] == -1 and reserve["check_in"] == NEW_IN.isoformat()
    assert reserve["booking_key"] != old_key
    assert release == {**release, "delta": 1, "booking_key": old_key}
    assert sent_emails[-1][1] == "rescheduled"

    # Отмена после переноса возвращает номер по новому ключу.
    resp = await client.post(f"/bookings/{booking['id']}/cancel", headers=auth())
    assert resp.status_code == 200
    last = json.loads(httpx_mock.get_requests(method="PATCH")[-1].content)
    assert last["booking_key"] == reserve["booking_key"]
    assert last["check_in"] == NEW_IN.isoformat()


async def test_reschedule_no_rooms_keeps_booking(client, httpx_mock, mock_happy_path):
    booking = await create(client, mock_happy_path)
    httpx_mock.add_response(method="GET", url=ROOM_RE(), json=room_json(available=0))
    resp = await client.post(
        f"/bookings/{booking['id']}/reschedule", json=NEW_DATES, headers=auth()
    )
    assert_error(resp, 409, "ROOM_NOT_AVAILABLE")
    again = (await client.get(f"/bookings/{booking['id']}", headers=auth())).json()
    assert again["check_in"] == booking["check_in"]


async def test_reschedule_release_fails_rolls_back(client, httpx_mock, mock_happy_path):
    booking = await create(client, mock_happy_path)
    httpx_mock.add_response(method="GET", url=ROOM_RE(), json=room_json())
    httpx_mock.add_response(method="PATCH", url=AVAIL_URL(), json=room_json())  # занять новые
    httpx_mock.add_exception(
        httpx.ConnectError("down"), method="PATCH", url=AVAIL_URL(), is_reusable=True
    )
    resp = await client.post(
        f"/bookings/{booking['id']}/reschedule", json=NEW_DATES, headers=auth()
    )
    assert_error(resp, 503, "HOTEL_SERVICE_UNAVAILABLE")
    again = (await client.get(f"/bookings/{booking['id']}", headers=auth())).json()
    assert again["check_in"] == booking["check_in"]


async def test_reschedule_rules(client, httpx_mock, mock_happy_path, session_maker):
    booking = await create(client, mock_happy_path)
    url = f"/bookings/{booking['id']}/reschedule"
    past = {"check_in": "2000-01-01", "check_out": "2000-01-03"}
    assert (await client.post(url, json=past, headers=auth())).status_code == 422
    same = {"check_in": booking["check_in"], "check_out": booking["check_out"]}
    resp = await client.post(url, json=same, headers=auth())
    assert resp.status_code == 200 and resp.json()["rescheduled_at"] is None

    other = await client.post(url, json=NEW_DATES, headers=auth(user_id=2))
    assert_error(other, 404, "BOOKING_NOT_FOUND")

    async with session_maker() as session:
        row = await session.get(Booking, booking["id"])
        row.check_in = date.today()
        await session.commit()
    resp = await client.post(url, json=NEW_DATES, headers=auth())
    assert_error(resp, 409, "BOOKING_CANNOT_BE_CHANGED")


async def test_reminder_sent_once_for_tomorrow(
    client, httpx_mock, mock_happy_path, session_maker, monkeypatch
):
    booking = await create(client, mock_happy_path)
    async with session_maker() as session:
        row = await session.get(Booking, booking["id"])
        row.check_in = date.today() + timedelta(days=1)
        row.check_out = date.today() + timedelta(days=3)
        await session.commit()

    sent = []

    async def fake_send(data, kind):
        sent.append((data.booking_id, kind))
        return True

    monkeypatch.setattr(main, "SessionLocal", session_maker)
    monkeypatch.setattr(main, "send_booking_email", fake_send)
    assert await main.send_reminders() == 1
    assert sent == [(booking["id"], "reminder")]
    assert await main.send_reminders() == 0


async def test_voucher_pdf(client, mock_happy_path):
    booking = await create(client, mock_happy_path)
    resp = await client.get(f"/bookings/{booking['id']}/voucher.pdf", headers=auth())
    assert resp.status_code == 200
    assert resp.headers["content-type"] == "application/pdf"
    assert resp.content.startswith(b"%PDF")
    other = await client.get(f"/bookings/{booking['id']}/voucher.pdf", headers=auth(user_id=2))
    assert_error(other, 404, "BOOKING_NOT_FOUND")


async def test_stats_for_admin_only(client, httpx_mock, mock_happy_path):
    first = await create(client, mock_happy_path)
    await create(client, mock_happy_path)
    httpx_mock.add_response(method="PATCH", url=AVAIL_URL(), json=room_json())
    await client.post(
        f"/bookings/{first['id']}/cancel", json={"reason": "Ошибся с датами"}, headers=auth()
    )

    assert_error(await client.get("/bookings/stats", headers=auth()), 403, "FORBIDDEN")
    resp = await client.get("/bookings/stats", headers=auth(role="admin"))
    assert resp.status_code == 200, resp.text
    data = resp.json()
    assert data["total"] == 2 and data["confirmed"] == 1 and data["cancelled"] == 1
    assert data["cancel_rate"] == 0.5
    assert data["revenue"] == [{"currency": "USD", "amount": 360.0}]
    assert data["top_hotels"][0]["hotel_name"] == "Hyatt Regency Dushanbe"
    assert len(data["last_30_days"]) == 30
    assert data["last_30_days"][-1]["bookings"] == 2
    assert data["cancel_reasons"] == [{"reason": "Ошибся с датами", "count": 1}]
