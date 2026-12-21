"""Удобства и фильтр, фото, сортировка, избранное, ответ владельца на отзыв."""

import pytest

from tests.test_hotel import HOTEL, ROOM, api  # noqa: F401  (фикстура api)
from tests.test_roles_reviews import (
    ADMIN,
    GUEST,
    MANAGER,
    OTHER_MANAGER,
    auth,
    book,
)

pytestmark = pytest.mark.asyncio


async def hotel_with_room(client, who, price="100.00", **extra):
    hotel = await client.post("/hotels", json={**HOTEL, **extra}, headers=who)
    assert hotel.status_code == 201, hotel.text
    room = await client.post(
        f"/hotels/{hotel.json()['id']}/rooms",
        json={**ROOM, "price_per_night": price},
        headers=who,
    )
    assert room.status_code == 201, room.text
    return hotel.json(), room.json()


async def test_amenities_and_photos(api):  # noqa: F811
    api, _ = api
    hotel, _ = await hotel_with_room(
        api,
        MANAGER,
        amenities=["pool", "wifi", "wifi"],
        photos=["https://example.com/a.jpg", "https://example.com/a.jpg"],
    )
    assert hotel["amenities"] == [
        "wifi",
        "pool",
    ]  # порядок из справочника, без повторов
    assert hotel["photos"] == ["https://example.com/a.jpg"]
    got = (await api.get(f"/hotels/{hotel['id']}")).json()
    assert got["amenities"] == ["wifi", "pool"]

    bad = await api.post(
        "/hotels", json={**HOTEL, "amenities": ["sauna"]}, headers=MANAGER
    )
    assert bad.status_code == 422
    bad = await api.post(
        "/hotels", json={**HOTEL, "photos": ["javascript:alert(1)"]}, headers=MANAGER
    )
    assert bad.status_code == 422


async def test_filter_by_amenities_and_sort(api):  # noqa: F811
    api, _ = api
    a, _ = await hotel_with_room(api, MANAGER, "150.00", amenities=["wifi", "pool"])
    b, _ = await hotel_with_room(api, MANAGER, "90.00", amenities=["wifi"])
    c, _ = await hotel_with_room(api, MANAGER, "120.00")

    ids = lambda resp: [r["hotel_id"] for r in resp.json()]
    assert ids(await api.get("/hotels", params={"amenities": "wifi"})) == [
        a["id"],
        b["id"],
    ]
    assert ids(await api.get("/hotels", params={"amenities": "wifi,pool"})) == [a["id"]]
    assert (await api.get("/hotels", params={"amenities": "sauna"})).status_code == 422

    asc = ids(await api.get("/hotels", params={"sort": "price_asc"}))
    assert asc == [b["id"], c["id"], a["id"]]
    desc = ids(await api.get("/hotels", params={"sort": "price_desc"}))
    assert desc == [a["id"], c["id"], b["id"]]
    assert (await api.get("/hotels", params={"sort": "nope"})).status_code == 422


async def test_sort_by_rating(api):  # noqa: F811
    api, _ = api
    low, low_room = await hotel_with_room(api, MANAGER)
    high, high_room = await hotel_with_room(api, MANAGER)
    for room, hotel, rating in [(low_room, low, 2), (high_room, high, 5)]:
        assert (await book(api, room["id"], 20)).status_code == 200
        resp = await api.post(
            f"/hotels/{hotel['id']}/reviews", json={"rating": rating}, headers=GUEST
        )
        assert resp.status_code == 201
    rows = (await api.get("/hotels", params={"sort": "rating_desc"})).json()
    assert [r["hotel_id"] for r in rows] == [high["id"], low["id"]]


async def test_favorites(api):  # noqa: F811
    api, _ = api
    hotel, _ = await hotel_with_room(api, MANAGER)
    assert (await api.get("/favorites")).status_code == 401
    assert (await api.get("/favorites", headers=GUEST)).json() == []
    assert (
        await api.put(f"/hotels/{hotel['id']}/favorite", headers=GUEST)
    ).status_code == 204
    # Повтор ничего не ломает.
    assert (
        await api.put(f"/hotels/{hotel['id']}/favorite", headers=GUEST)
    ).status_code == 204
    favs = (await api.get("/favorites", headers=GUEST)).json()
    assert [h["id"] for h in favs] == [hotel["id"]]
    # У другого пользователя — своё избранное.
    assert (await api.get("/favorites", headers=auth(21))).json() == []
    assert (await api.put("/hotels/999/favorite", headers=GUEST)).status_code == 404

    assert (
        await api.delete(f"/hotels/{hotel['id']}/favorite", headers=GUEST)
    ).status_code == 204
    assert (await api.get("/favorites", headers=GUEST)).json() == []


async def test_owner_replies_to_review(api):  # noqa: F811
    api, _ = api
    hotel, room = await hotel_with_room(api, MANAGER)
    assert (await book(api, room["id"], 20)).status_code == 200
    review = (
        await api.post(
            f"/hotels/{hotel['id']}/reviews",
            json={"rating": 4, "comment": "Хорошо"},
            headers=GUEST,
        )
    ).json()
    assert review["reply"] is None

    url = f"/reviews/{review['id']}/reply"
    assert (
        await api.put(url, json={"text": "Спасибо!"}, headers=GUEST)
    ).status_code == 403
    other = await api.put(url, json={"text": "Спасибо!"}, headers=OTHER_MANAGER)
    assert other.status_code == 403
    resp = await api.put(url, json={"text": "  Спасибо!  "}, headers=MANAGER)
    assert resp.status_code == 200, resp.text
    assert resp.json()["reply"] == "Спасибо!"
    assert resp.json()["reply_at"] is not None

    listed = (await api.get(f"/hotels/{hotel['id']}/reviews")).json()
    assert listed[0]["reply"] == "Спасибо!"
    assert (await api.put(url, json={"text": ""}, headers=MANAGER)).status_code == 422

    removed = await api.delete(url, headers=ADMIN)
    assert removed.status_code == 200 and removed.json()["reply"] is None
    assert (
        await api.put("/reviews/999/reply", json={"text": "x"}, headers=ADMIN)
    ).status_code == 404


PNG = b"\x89PNG\r\n\x1a\n" + b"\x00" * 64


async def test_upload_photo_and_use_it(api, tmp_path, monkeypatch):  # noqa: F811
    api, _ = api
    from app.config import settings

    monkeypatch.setattr(settings, "media_dir", str(tmp_path))
    png = {"Content-Type": "image/png"}

    # Гость не может загружать фото
    assert (
        await api.post("/uploads", content=PNG, headers={**GUEST, **png})
    ).status_code == 403

    bad = await api.post(
        "/uploads", content=b"not an image", headers={**MANAGER, **png}
    )
    assert bad.status_code == 415
    assert bad.json()["error"]["code"] == "UNSUPPORTED_MEDIA"

    up = await api.post("/uploads", content=PNG, headers={**MANAGER, **png})
    assert up.status_code == 201, up.text
    url = up.json()["url"]
    assert url.startswith("/media/") and url.endswith(".png")

    file = await api.get(url)
    assert file.status_code == 200
    assert file.headers["content-type"] == "image/png"
    assert file.content == PNG

    # Ссылку на загруженное фото можно сохранить в отель вместе с обычными
    hotel, _ = await hotel_with_room(
        api, MANAGER, photos=[url, "https://example.com/b.jpg"]
    )
    assert hotel["photos"] == [url, "https://example.com/b.jpg"]

    # Чужие пути не отдаются
    assert (await api.get("/media/..%2Fhotels.db")).status_code == 404
    assert (await api.get("/media/" + "0" * 32 + ".png")).status_code == 404
