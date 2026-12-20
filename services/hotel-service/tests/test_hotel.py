import asyncio
from datetime import UTC, date, datetime, timedelta
from uuid import uuid4

import httpx
import jwt
import pytest
import pytest_asyncio
from sqlalchemy import event, text
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine

from app import cache
from app.config import settings
from app.db import Base, session
from app.main import app

pytestmark = pytest.mark.asyncio
HOTEL = {
    "name": "Test",
    "city": "Dushanbe",
    "address": "1",
    "country": "TJ",
    "rating": "4.5",
}
ROOM = {
    "room_type": "standard",
    "price_per_night": "120.25",
    "currency": "USD",
    "total_rooms": 1,
    "available_rooms": 1,
}


def headers(role="admin", token_type="access"):
    payload = {
        "sub": "1",
        "role": role,
        "exp": datetime.now(UTC) + timedelta(minutes=5),
    }
    if token_type is not None:
        payload["type"] = token_type
    return {
        "Authorization": "Bearer "
        + jwt.encode(
            payload, settings.jwt_secret_key.get_secret_value(), algorithm="HS256"
        )
    }


@pytest_asyncio.fixture
async def api(monkeypatch):
    schema = "test_" + uuid4().hex
    root = create_async_engine(settings.database_url)
    async with root.begin() as conn:
        await conn.execute(text(f"CREATE SCHEMA {schema}"))
    engine = create_async_engine(
        settings.database_url, connect_args={"server_settings": {"search_path": schema}}
    )
    sessions = async_sessionmaker(engine, expire_on_commit=False)

    async def isolated():
        async with sessions() as db:
            yield db

    try:
        async with engine.begin() as conn:
            await conn.run_sync(Base.metadata.create_all)
        app.dependency_overrides[session] = isolated
        monkeypatch.setattr(cache, "listener", cache.CatalogListener())
        async with httpx.AsyncClient(
            transport=httpx.ASGITransport(app=app), base_url="http://hotel"
        ) as client:
            yield client, engine
    finally:
        app.dependency_overrides.clear()
        await cache.listener.close()
        if cache.client:
            await cache.client.aclose()
        await engine.dispose()
        async with root.begin() as conn:
            await conn.execute(text(f"DROP SCHEMA {schema} CASCADE"))
        await root.dispose()


async def create(client):
    hotel = await client.post("/hotels", json=HOTEL, headers=headers())
    assert hotel.status_code == 201
    url = f"/hotels/{hotel.json()['id']}/rooms"
    room = await client.post(url, json=ROOM, headers=headers())
    assert room.status_code == 201
    return url, room.json()


@pytest.mark.parametrize("token_type", ["refresh", None])
async def test_catalog_requires_access_token(token_type):
    async with httpx.AsyncClient(
        transport=httpx.ASGITransport(app=app), base_url="http://hotel"
    ) as client:
        response = await client.post(
            "/hotels", json=HOTEL, headers=headers(token_type=token_type)
        )
    assert response.status_code == 401
    assert response.json()["error"]["code"] == "INVALID_TOKEN"


async def test_catalog(api):
    client, _ = api
    assert (await client.post("/hotels", json=HOTEL)).status_code == 401
    assert (
        await client.post("/hotels", json=HOTEL, headers=headers("guest"))
    ).status_code == 403
    url, room = await create(client)
    assert room == {
        "id": 1,
        "hotel_id": 1,
        "city": "Dushanbe",
        "hotel_name": "Test",
        "room_type": "standard",
        "price_per_night": 120.25,
        "currency": "USD",
        "available_rooms": 1,
    }
    assert (await client.get(url)).json() == [room]
    assert (
        await client.get("/hotels?city=dushanbe&min_price=120&max_price=121")
    ).json() == [room]
    for query in ["page=2", "max_price=120", "city=Khujand"]:
        assert (await client.get("/hotels?" + query)).json() == []
    for query in ["check_in=2030-01-01", "min_price=2&max_price=1", "page=0"]:
        response = await client.get("/hotels?" + query)
        assert response.json()["error"]["status"] == 422
    assert (
        await client.put(
            "/hotels/1", json={**HOTEL, "name": "Garden"}, headers=headers()
        )
    ).json()["name"] == "Garden"
    assert (
        await client.put(
            "/rooms/1", json={**ROOM, "room_type": "suite"}, headers=headers()
        )
    ).json()["room_type"] == "suite"
    assert (await client.delete("/rooms/1", headers=headers())).status_code == 204
    assert (await client.get("/rooms/1")).json()["error"]["code"] == "ROOM_NOT_FOUND"
    assert (await client.delete("/hotels/1", headers=headers())).status_code == 204


async def test_overlapping_stays(api):
    client, _ = api
    await create(client)
    start = date.today() + timedelta(days=10)
    end = start + timedelta(days=2)
    dates = {"check_in": str(start), "check_out": str(end)}
    token = {
        "Authorization": "Bearer " + settings.booking_service_token.get_secret_value()
    }

    async def change(payload):
        return await client.patch("/rooms/1/availability", json=payload, headers=token)

    payloads = [dict(**dates, booking_key=str(uuid4()), delta=-1) for _ in range(8)]
    results = await asyncio.gather(*(change(p) for p in payloads))
    assert sorted(r.status_code for r in results) == [200] + [409] * 7
    winner = next(p for p, r in zip(payloads, results) if r.status_code == 200)
    assert (await change(winner)).json()["available_rooms"] == 0
    assert (await client.get("/hotels", params=dates)).json() == []
    assert (
        await client.get(
            "/hotels",
            params={"check_in": str(end), "check_out": str(end + timedelta(days=1))},
        )
    ).json()[0]["available_rooms"] == 1
    assert (await client.delete("/hotels/1", headers=headers())).status_code == 409
    for _ in range(2):
        assert (await change({**winner, "delta": 1})).json()["available_rooms"] == 1
    assert (await client.get("/hotels", params=dates)).json()[0]["available_rooms"] == 1


async def test_cache_skips_sql(api):
    client, engine = api
    if not cache.client:
        pytest.skip("Для проверки кэша задайте REDIS_URL")
    await create(client)
    queries = []

    @event.listens_for(engine.sync_engine, "before_cursor_execute")
    def count(conn, cursor, statement, parameters, context, executemany):
        queries.append(statement)

    first = await client.get("/hotels")
    assert first.status_code == 200 and queries
    queries.clear()
    assert (await client.get("/hotels")).json() == first.json()
    assert queries == []
    await client.put(
        "/rooms/1", json={**ROOM, "price_per_night": "150.25"}, headers=headers()
    )
    assert (await client.get("/hotels")).json()[0]["price_per_night"] == 150.25


async def test_partial_overlap_and_checkout(api):
    client, _ = api
    await create(client)
    start = date.today() + timedelta(days=10)

    async def reserve(arrival, departure):
        return await client.patch(
            "/rooms/1/availability",
            headers={
                "Authorization": "Bearer "
                + settings.booking_service_token.get_secret_value()
            },
            json={
                "check_in": str(start + timedelta(days=arrival)),
                "check_out": str(start + timedelta(days=departure)),
                "booking_key": str(uuid4()),
                "delta": -1,
            },
        )

    assert (await reserve(0, 3)).status_code == 200
    conflict = await reserve(2, 4)
    assert conflict.status_code == 409
    assert conflict.json()["error"]["code"] == "AVAILABILITY_CONFLICT"
    assert (await reserve(3, 4)).status_code == 200
    # The first night is free, but the second overlaps; both changes must roll back.
    assert (await reserve(-1, 1)).status_code == 409
    assert (await reserve(-1, 0)).status_code == 200


async def test_cache_recovers_after_booking(api, monkeypatch):
    from redis.exceptions import ConnectionError as RedisConnectionError

    client, _ = api
    if cache.client is None:
        pytest.skip("Для проверки восстановления задайте REDIS_URL")
    await create(client)
    start = date.today() + timedelta(days=10)
    dates = {"check_in": str(start), "check_out": str(start + timedelta(days=1))}
    assert (await client.get("/hotels", params=dates)).json()[0]["available_rooms"] == 1

    async def unavailable(*args, **kwargs):
        raise RedisConnectionError("Redis offline")

    with monkeypatch.context() as outage:
        outage.setattr(cache.client, "get", unavailable)
        outage.setattr(cache.client, "set", unavailable)
        response = await client.patch(
            "/rooms/1/availability",
            headers={
                "Authorization": "Bearer "
                + settings.booking_service_token.get_secret_value()
            },
            json={**dates, "booking_key": str(uuid4()), "delta": -1},
        )
        assert response.status_code == 200
        assert (await client.get("/hotels", params=dates)).json() == []
    assert (await client.get("/hotels", params=dates)).json() == []


async def test_listener_observes_other_worker_and_reconnects(api):
    _, engine = api
    other_worker = cache.CatalogListener()
    try:
        before = await other_worker.generation()
        assert before
        async with async_sessionmaker(engine)() as db:
            await cache.commit_catalog(db)
        async with asyncio.timeout(2):
            while other_worker.version == before:
                await asyncio.sleep(0.01)
        old = other_worker.version
        await other_worker.connection.close()
        new = await other_worker.generation()
        assert new and new != old
    finally:
        await other_worker.close()


async def test_openapi_describes_room_price_and_errors():
    spec = app.openapi()
    price = spec["components"]["schemas"]["RoomView"]["properties"]["price_per_night"]
    assert price["type"] == "number"
    responses = spec["paths"]["/rooms/{id}/availability"]["patch"]["responses"]
    for status in ["401", "403", "404", "409", "422"]:
        content = responses[status]["content"]["application/json"]
        assert content["schema"]["$ref"].endswith("/ErrorResponse")
    assert (
        responses["409"]["content"]["application/json"]["example"]["error"]["code"]
        == "AVAILABILITY_CONFLICT"
    )
