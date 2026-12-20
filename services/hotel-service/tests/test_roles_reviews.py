from datetime import UTC, date, datetime, timedelta
from uuid import uuid4

import jwt
import pytest

from app.config import settings
from tests.test_hotel import HOTEL, ROOM, api  # noqa: F401  (фикстура api)

pytestmark = pytest.mark.asyncio


def auth(user_id, role="guest", email=None):
    payload = {
        "sub": str(user_id),
        "role": role,
        "type": "access",
        "email": email or f"user{user_id}@example.com",
        "exp": datetime.now(UTC) + timedelta(minutes=5),
    }
    token = jwt.encode(
        payload, settings.jwt_secret_key.get_secret_value(), algorithm="HS256"
    )
    return {"Authorization": f"Bearer {token}"}


ADMIN = auth(1, "admin")
MANAGER = auth(10, "manager")
OTHER_MANAGER = auth(11, "manager")
GUEST = auth(20, "guest", "ali@example.com")
SERVICE = {
    "Authorization": "Bearer " + settings.booking_service_token.get_secret_value()
}


async def make_hotel(client, who):
    hotel = await client.post("/hotels", json=HOTEL, headers=who)
    assert hotel.status_code == 201, hotel.text
    room = await client.post(
        f"/hotels/{hotel.json()['id']}/rooms", json=ROOM, headers=who
    )
    assert room.status_code == 201, room.text
    return hotel.json(), room.json()


async def book(client, room_id, user_id, key=None, offset=0):
    start = date.today() + timedelta(days=5 + offset)
    return await client.patch(
        f"/rooms/{room_id}/availability",
        headers=SERVICE,
        json={
            "booking_key": key or str(uuid4()),
            "delta": -1,
            "check_in": str(start),
            "check_out": str(start + timedelta(days=1)),
            "user_id": user_id,
        },
    )


async def test_manager_creates_and_manages_only_own_hotels(api):  # noqa: F811
    client, _ = api
    hotel, room = await make_hotel(client, MANAGER)
    assert hotel["owner_id"] == 10
    assert hotel["rating"] == 0 and hotel["reviews_count"] == 0

    edit = {**HOTEL, "name": "Renamed"}
    assert (
        await client.put(f"/hotels/{hotel['id']}", json=edit, headers=MANAGER)
    ).status_code == 200

    # чужой менеджер и гость не могут менять отель и номера
    for who, code in [(OTHER_MANAGER, 403), (GUEST, 403)]:
        assert (
            await client.put(f"/hotels/{hotel['id']}", json=edit, headers=who)
        ).status_code == code
        assert (
            await client.put(f"/rooms/{room['id']}", json=ROOM, headers=who)
        ).status_code == code
        assert (
            await client.delete(f"/rooms/{room['id']}", headers=who)
        ).status_code == code
        resp = await client.post(f"/hotels/{hotel['id']}/rooms", json=ROOM, headers=who)
        assert resp.status_code == code
    forbidden = await client.delete(f"/hotels/{hotel['id']}", headers=OTHER_MANAGER)
    assert forbidden.json()["error"]["code"] == "FORBIDDEN"

    # админ может всё
    assert (
        await client.put(f"/rooms/{room['id']}", json=ROOM, headers=ADMIN)
    ).status_code == 200
    assert (
        await client.delete(f"/hotels/{hotel['id']}", headers=MANAGER)
    ).status_code == 204


async def test_my_hotels(api):  # noqa: F811
    client, _ = api
    mine, _ = await make_hotel(client, MANAGER)
    await make_hotel(client, OTHER_MANAGER)
    await make_hotel(client, ADMIN)

    assert [
        h["id"] for h in (await client.get("/hotels/mine", headers=MANAGER)).json()
    ] == [mine["id"]]
    every = (await client.get("/hotels/mine", headers=ADMIN)).json()
    assert len(every) == 3
    assert every[0]["rooms"] == [
        {
            "id": 1,
            "room_type": "standard",
            "price_per_night": 120.25,
            "currency": "USD",
            "total_rooms": 1,
            "available_rooms": 1,
        }
    ]
    assert (await client.get("/hotels/mine", headers=GUEST)).status_code == 403
    assert (await client.get("/hotels/mine")).status_code == 401


async def test_guest_cannot_create_hotel(api):  # noqa: F811
    client, _ = api
    resp = await client.post("/hotels", json=HOTEL, headers=GUEST)
    assert resp.status_code == 403


async def test_review_requires_booking_and_updates_rating(api):  # noqa: F811
    client, _ = api
    hotel, room = await make_hotel(client, MANAGER)
    url = f"/hotels/{hotel['id']}/reviews"

    denied = await client.post(
        url, json={"rating": 5, "comment": "Супер"}, headers=GUEST
    )
    assert denied.status_code == 403
    assert denied.json()["error"]["code"] == "REVIEW_NOT_ALLOWED"
    assert (await client.post(url, json={"rating": 5})).status_code == 401

    key = str(uuid4())
    assert (await book(client, room["id"], 20, key)).status_code == 200
    first = await client.post(
        url, json={"rating": 5, "comment": "Супер"}, headers=GUEST
    )
    assert first.status_code == 201
    assert first.json()["author"] == "ali"

    # второй гость с бронью ставит 4 → средняя 4.5
    other = auth(21)
    assert (await book(client, room["id"], 21, offset=3)).status_code == 200
    assert (
        await client.post(url, json={"rating": 4}, headers=other)
    ).status_code == 201
    info = (await client.get(f"/hotels/{hotel['id']}")).json()
    assert info["rating"] == 4.5 and info["reviews_count"] == 2

    # повторный отзыв того же гостя изменяет его, а не добавляет второй
    edit = await client.post(
        url, json={"rating": 3, "comment": "Так себе"}, headers=GUEST
    )
    assert edit.status_code == 200
    reviews = (await client.get(url)).json()
    assert len(reviews) == 2 and reviews[0]["comment"] == "Так себе"
    assert (await client.get(f"/hotels/{hotel['id']}")).json()["rating"] == 3.5

    # чужой отзыв удалить нельзя, свой — можно, админ — любой
    review_id = edit.json()["id"]
    assert (
        await client.delete(f"/reviews/{review_id}", headers=other)
    ).status_code == 403
    assert (
        await client.delete(f"/reviews/{review_id}", headers=GUEST)
    ).status_code == 204
    assert (await client.get(f"/hotels/{hotel['id']}")).json()["rating"] == 4
    assert (
        await client.delete(f"/reviews/{reviews[1]['id']}", headers=ADMIN)
    ).status_code == 204
    info = (await client.get(f"/hotels/{hotel['id']}")).json()
    assert info["rating"] == 0 and info["reviews_count"] == 0


async def test_cancelled_booking_does_not_allow_review(api):  # noqa: F811
    client, _ = api
    hotel, room = await make_hotel(client, MANAGER)
    key = str(uuid4())
    await book(client, room["id"], 20, key)
    start = date.today() + timedelta(days=5)
    cancel = await client.patch(
        f"/rooms/{room['id']}/availability",
        headers=SERVICE,
        json={
            "booking_key": key,
            "delta": 1,
            "check_in": str(start),
            "check_out": str(start + timedelta(days=1)),
        },
    )
    assert cancel.status_code == 200
    resp = await client.post(
        f"/hotels/{hotel['id']}/reviews", json={"rating": 5}, headers=GUEST
    )
    assert resp.status_code == 403


async def test_review_validation(api):  # noqa: F811
    client, _ = api
    hotel, room = await make_hotel(client, MANAGER)
    await book(client, room["id"], 20)
    for bad in [{"rating": 0}, {"rating": 6}, {"rating": 5, "comment": "x" * 2001}]:
        resp = await client.post(
            f"/hotels/{hotel['id']}/reviews", json=bad, headers=GUEST
        )
        assert resp.status_code == 422
    assert (await client.get("/hotels/999/reviews")).status_code == 404
