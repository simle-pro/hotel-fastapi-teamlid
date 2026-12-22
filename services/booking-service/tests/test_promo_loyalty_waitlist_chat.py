"""Промокоды, бонусы за поездки, лист ожидания и чат с отелем (REST и WebSocket)."""

import re
from datetime import date, timedelta

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine

from app.db.base import Base
from app.db.session import get_session, get_session_maker
from app.main import app
from app.services import waitlist as waitlist_service
from tests.conftest import (
    AVAIL_URL,
    CHECK_IN,
    CHECK_OUT,
    HOTEL_URL,
    ROOM_RE,
    USER_RE,
    assert_error,
    auth,
    booking_body,
    room_json,
    user_json,
)

ADMIN = {"user_id": 99, "role": "admin"}
HOTEL_RE = re.compile(rf"{HOTEL_URL}/hotels/5$")


def hotel_json(owner_id=7):
    return {"id": 5, "name": "Hyatt Regency Dushanbe", "owner_id": owner_id}


# ---------- Промокоды ----------


async def test_promo_admin_crud_and_public_flag(client):
    body = {"code": " summer10 ", "percent": 10, "description": "Летняя скидка"}
    resp = await client.post("/promo-codes", json=body, headers=auth())
    assert_error(resp, 403, "FORBIDDEN")

    resp = await client.post("/promo-codes", json=body, headers=auth(**ADMIN))
    assert resp.status_code == 201, resp.text
    promo = resp.json()
    assert promo["code"] == "SUMMER10" and promo["is_public"] is False and promo["uses"] == 0

    again = await client.post("/promo-codes", json=body, headers=auth(**ADMIN))
    assert_error(again, 409, "PROMO_CODE_EXISTS")

    # Не публичный код никому не показывается, но работает.
    assert (await client.get("/promo-codes/public")).json() == []
    check = await client.get("/promo-codes/check", params={"code": "summer10"}, headers=auth())
    assert check.json() == {"code": "SUMMER10", "percent": 10, "description": "Летняя скидка"}

    # Галочка «показать всем».
    resp = await client.patch(
        f"/promo-codes/{promo['id']}", json={"is_public": True}, headers=auth(**ADMIN)
    )
    assert resp.json()["is_public"] is True
    public = (await client.get("/promo-codes/public")).json()
    assert [p["code"] for p in public] == ["SUMMER10"]

    # Выключенный и истёкший — не показываются и не принимаются.
    await client.patch(f"/promo-codes/{promo['id']}", json={"active": False}, headers=auth(**ADMIN))
    assert (await client.get("/promo-codes/public")).json() == []
    check = await client.get("/promo-codes/check", params={"code": "SUMMER10"}, headers=auth())
    assert_error(check, 422, "PROMO_CODE_INVALID")

    expired = {"code": "OLD", "percent": 5, "is_public": True}
    expired["valid_until"] = (date.today() - timedelta(days=1)).isoformat()
    await client.post("/promo-codes", json=expired, headers=auth(**ADMIN))
    assert (await client.get("/promo-codes/public")).json() == []

    listed = (await client.get("/promo-codes", headers=auth(**ADMIN))).json()
    assert {p["code"] for p in listed} == {"SUMMER10", "OLD"}
    resp = await client.delete(f"/promo-codes/{promo['id']}", headers=auth(**ADMIN))
    assert resp.status_code == 204


async def test_promo_validation(client):
    bad = await client.post(
        "/promo-codes", json={"code": "ок", "percent": 10}, headers=auth(**ADMIN)
    )
    assert_error(bad, 422, "VALIDATION_ERROR")
    bad = await client.post(
        "/promo-codes", json={"code": "BIG", "percent": 95}, headers=auth(**ADMIN)
    )
    assert_error(bad, 422, "VALIDATION_ERROR")


async def test_booking_with_promo_gets_discount_and_counts_use(client, mock_happy_path):
    await client.post(
        "/promo-codes",
        json={"code": "WELCOME", "percent": 15, "max_uses": 1},
        headers=auth(**ADMIN),
    )
    mock_happy_path()
    resp = await client.post(
        "/bookings", json={**booking_body(), "promo_code": "welcome"}, headers=auth()
    )
    assert resp.status_code == 201, resp.text
    data = resp.json()
    assert data["base_price"] == 360.0
    assert data["promo_code"] == "WELCOME" and data["promo_percent"] == 15
    assert data["discount"] == 54.0
    assert data["total_price"] == 306.0

    listed = (await client.get("/promo-codes", headers=auth(**ADMIN))).json()
    assert listed[0]["uses"] == 1
    # Лимит исчерпан — код больше не принимается.
    check = await client.get("/promo-codes/check", params={"code": "WELCOME"}, headers=auth())
    assert_error(check, 422, "PROMO_CODE_INVALID")


async def test_promo_once_per_guest_until_cancelled(client, mock_happy_path, httpx_mock):
    await client.post("/promo-codes", json={"code": "ONCE", "percent": 10}, headers=auth(**ADMIN))
    mock_happy_path()
    first = await client.post(
        "/bookings", json={**booking_body(), "promo_code": "once"}, headers=auth()
    )
    assert first.status_code == 201, first.text

    # Второй раз тот же гость код применить не может — ни в проверке, ни в брони.
    check = await client.get("/promo-codes/check", params={"code": "ONCE"}, headers=auth())
    assert_error(check, 409, "PROMO_CODE_ALREADY_USED")
    httpx_mock.add_response(method="GET", url=USER_RE(1), json=user_json(1))
    httpx_mock.add_response(method="GET", url=ROOM_RE(10), json=room_json(10, 3))
    again = await client.post(
        "/bookings", json={**booking_body(), "promo_code": "ONCE"}, headers=auth()
    )
    assert_error(again, 409, "PROMO_CODE_ALREADY_USED")

    # Другой гость — может.
    other = await client.get("/promo-codes/check", params={"code": "ONCE"}, headers=auth(user_id=2))
    assert other.status_code == 200, other.text

    # После отмены брони код снова доступен, а использование возвращается в лимит.
    httpx_mock.add_response(method="PATCH", url=AVAIL_URL(), json=room_json())
    cancel = await client.post(f"/bookings/{first.json()['id']}/cancel", headers=auth())
    assert cancel.status_code == 200, cancel.text
    listed = (await client.get("/promo-codes", headers=auth(**ADMIN))).json()
    assert listed[0]["uses"] == 0
    check = await client.get("/promo-codes/check", params={"code": "ONCE"}, headers=auth())
    assert check.status_code == 200, check.text


async def test_promo_once_per_guest_enforced_by_database(session_maker):
    """Даже если две брони прошли проверку одновременно, база пропустит только одну."""
    from sqlalchemy.exc import IntegrityError

    from app.models.booking import Booking

    def make(key, status="confirmed"):
        return Booking(
            user_id=1,
            room_id=10,
            check_in=CHECK_IN,
            check_out=CHECK_OUT,
            nights=3,
            total_price=100,
            promo_code="RACE",
            status=status,
            booking_key=key,
            hotel_id=5,
            hotel_name="H",
            room_type="standard",
            price_per_night=40,
        )

    async with session_maker() as session:
        session.add_all([make("a"), make("b", "cancelled")])
        await session.commit()
        session.add(make("c", "pending"))
        with pytest.raises(IntegrityError):
            await session.commit()


async def test_booking_with_unknown_promo_is_rejected(client, httpx_mock):
    httpx_mock.add_response(method="GET", url=USER_RE(), json=user_json())
    httpx_mock.add_response(method="GET", url=ROOM_RE(), json=room_json())
    resp = await client.post(
        "/bookings", json={**booking_body(), "promo_code": "NOPE"}, headers=auth()
    )
    assert_error(resp, 422, "PROMO_CODE_INVALID")


# ---------- Бонусы ----------


async def test_loyalty_levels_and_discount(client, mock_happy_path):
    resp = await client.get("/loyalty/me", headers=auth())
    data = resp.json()
    assert data["points"] == 0 and data["level"]["code"] == "base"
    assert data["next_level"]["code"] == "silver" and data["points_to_next"] == 1000

    # Две брони по 3 ночи: 2*200 + 6*100 = 1000 баллов → «Серебро».
    for days in (0, 30):
        mock_happy_path()
        body = booking_body(
            check_in=CHECK_IN + timedelta(days=days), check_out=CHECK_OUT + timedelta(days=days)
        )
        assert (await client.post("/bookings", json=body, headers=auth())).status_code == 201
    data = (await client.get("/loyalty/me", headers=auth())).json()
    assert data["points"] == 1000 and data["trips"] == 2 and data["nights"] == 6
    assert data["level"]["code"] == "silver" and data["level"]["discount_percent"] == 3

    # Следующая бронь получает скидку уровня.
    mock_happy_path()
    body = booking_body(
        check_in=CHECK_IN + timedelta(days=60), check_out=CHECK_OUT + timedelta(days=60)
    )
    booking = (await client.post("/bookings", json=body, headers=auth())).json()
    assert booking["loyalty_percent"] == 3
    assert booking["total_price"] == 349.2  # 360 − 3%


# ---------- Лист ожидания ----------


async def test_waitlist_join_and_notify_on_cancel(
    client, httpx_mock, mock_happy_path, session_maker, monkeypatch
):
    sent = []

    async def fake_send(data):
        sent.append(data)
        return True

    monkeypatch.setattr(waitlist_service, "send_waitlist_email", fake_send)
    body = booking_body()

    # Свободно — в лист ожидания не нужно.
    httpx_mock.add_response(method="GET", url=ROOM_RE(), json=room_json(available=2))
    resp = await client.post("/waitlist", json=body, headers=auth(user_id=2))
    assert_error(resp, 409, "WAITLIST_CONFLICT")

    # Гость 1 бронирует последний номер, гость 2 встаёт в очередь.
    mock_happy_path(available=1)
    booking = (await client.post("/bookings", json=body, headers=auth())).json()
    httpx_mock.add_response(method="GET", url=ROOM_RE(), json=room_json(available=0))
    resp = await client.post("/waitlist", json=body, headers=auth(user_id=2))
    assert resp.status_code == 201, resp.text
    entry = resp.json()
    assert entry["status"] == "waiting" and entry["hotel_name"] == "Hyatt Regency Dushanbe"
    mine = (await client.get("/waitlist", headers=auth(user_id=2))).json()
    assert [e["id"] for e in mine] == [entry["id"]]

    # Отмена освобождает номер → гостю 2 уходит письмо.
    httpx_mock.add_response(method="PATCH", url=AVAIL_URL(), json=room_json())
    httpx_mock.add_response(method="GET", url=ROOM_RE(), json=room_json(available=1))
    resp = await client.delete(f"/bookings/{booking['id']}", headers=auth())
    assert resp.status_code == 200
    assert len(sent) == 1 and sent[0].to == "user2@example.com"
    mine = (await client.get("/waitlist", headers=auth(user_id=2))).json()
    assert mine[0]["status"] == "notified" and mine[0]["notified_at"].endswith("Z")

    # Чужую запись удалить нельзя, свою — можно.
    assert_error(
        await client.delete(f"/waitlist/{entry['id']}", headers=auth()), 404, "WAITLIST_NOT_FOUND"
    )
    resp = await client.delete(f"/waitlist/{entry['id']}", headers=auth(user_id=2))
    assert resp.status_code == 204


# ---------- Чат (REST) ----------


async def test_chat_guest_and_manager(client, httpx_mock):
    httpx_mock.add_response(method="GET", url=HOTEL_RE, json=hotel_json(owner_id=7))
    httpx_mock.add_response(method="GET", url=USER_RE(1), json=user_json(1))
    resp = await client.post("/chats", json={"hotel_id": 5}, headers=auth())
    assert resp.status_code == 200, resp.text
    thread = resp.json()
    assert (
        thread["hotel_name"] == "Hyatt Regency Dushanbe" and thread["guest_name"] == "Aziz Davlatov"
    )
    assert thread["me"] == "guest"

    # Повторное «написать отелю» открывает ту же переписку без запросов к сервисам.
    again = await client.post("/chats", json={"hotel_id": 5}, headers=auth())
    assert again.json()["id"] == thread["id"]

    tid = thread["id"]
    resp = await client.post(
        f"/chats/{tid}/messages", json={"text": " Есть парковка? "}, headers=auth()
    )
    assert resp.status_code == 201 and resp.json()["text"] == "Есть парковка?"

    # Менеджер (владелец отеля) видит переписку и непрочитанное.
    manager = auth(user_id=7, role="manager")
    assert (await client.get("/chats/unread", headers=manager)).json() == {"unread": 1}
    listed = (await client.get("/chats", headers=manager)).json()
    assert listed[0]["me"] == "staff" and listed[0]["unread"] == 1
    assert listed[0]["last_message"] == "Есть парковка?"
    await client.post(f"/chats/{tid}/messages", json={"text": "Да, бесплатная"}, headers=manager)
    await client.post(f"/chats/{tid}/read", headers=manager)
    assert (await client.get("/chats/unread", headers=manager)).json() == {"unread": 0}

    msgs = (await client.get(f"/chats/{tid}/messages", headers=auth())).json()
    assert [(m["sender_role"], m["text"]) for m in msgs] == [
        ("guest", "Есть парковка?"),
        ("staff", "Да, бесплатная"),
    ]
    newer = (
        await client.get(
            f"/chats/{tid}/messages", params={"after_id": msgs[0]["id"]}, headers=auth()
        )
    ).json()
    assert [m["text"] for m in newer] == ["Да, бесплатная"]

    # Посторонний не видит переписку, администратор — видит.
    assert_error(
        await client.get(f"/chats/{tid}/messages", headers=auth(user_id=3)), 404, "CHAT_NOT_FOUND"
    )
    assert (await client.get(f"/chats/{tid}/messages", headers=auth(**ADMIN))).status_code == 200


async def test_owner_cannot_chat_with_own_hotel(client, httpx_mock):
    httpx_mock.add_response(method="GET", url=HOTEL_RE, json=hotel_json(owner_id=1))
    resp = await client.post("/chats", json={"hotel_id": 5}, headers=auth())
    assert_error(resp, 403, "FORBIDDEN")


# ---------- Чат (WebSocket) ----------


@pytest.fixture
def ws_client(tmp_path):
    url = f"sqlite+aiosqlite:///{tmp_path / 'ws.db'}"
    sync = create_engine(f"sqlite:///{tmp_path / 'ws.db'}")
    Base.metadata.create_all(sync)
    sync.dispose()
    engine = create_async_engine(url)
    maker = async_sessionmaker(engine, expire_on_commit=False)

    async def override_session():
        async with maker() as session:
            yield session

    app.dependency_overrides[get_session] = override_session
    app.dependency_overrides[get_session_maker] = lambda: maker
    with TestClient(app) as tc:
        yield tc
    app.dependency_overrides.clear()


def test_websocket_delivers_messages_to_both_sides(ws_client, httpx_mock):
    httpx_mock.add_response(method="GET", url=HOTEL_RE, json=hotel_json(owner_id=7))
    httpx_mock.add_response(method="GET", url=USER_RE(1), json=user_json(1))
    tid = ws_client.post("/chats", json={"hotel_id": 5}, headers=auth()).json()["id"]

    guest_token = auth()["Authorization"].split()[1]
    manager_token = auth(user_id=7, role="manager")["Authorization"].split()[1]
    with (
        ws_client.websocket_connect(f"/ws/chat?token={guest_token}") as guest,
        ws_client.websocket_connect(f"/ws/chat?token={manager_token}") as manager,
    ):
        assert guest.receive_json() == {"type": "hello", "user_id": 1}
        assert manager.receive_json() == {"type": "hello", "user_id": 7}

        guest.send_json({"type": "send", "thread_id": tid, "text": "Здравствуйте!"})
        for ws in (guest, manager):
            event = ws.receive_json()
            assert event["type"] == "message"
            assert event["message"]["text"] == "Здравствуйте!"
        assert event["thread"]["unread"] == 1 and event["thread"]["me"] == "staff"

        manager.send_json({"type": "read", "thread_id": tid})
        assert manager.receive_json()["thread"]["unread"] == 0

        manager.send_json({"type": "send", "thread_id": 999, "text": "x"})
        assert manager.receive_json()["error"]["code"] == "CHAT_NOT_FOUND"
        guest.send_json({"type": "ping"})
        assert guest.receive_json() == {"type": "pong"}


def test_websocket_rejects_bad_token(ws_client):
    from starlette.websockets import WebSocketDisconnect

    with pytest.raises(WebSocketDisconnect) as exc:
        with ws_client.websocket_connect("/ws/chat?token=bad") as ws:
            ws.receive_json()
    assert exc.value.code == 4401
