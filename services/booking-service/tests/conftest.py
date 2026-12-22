import os

os.environ.update(
    DATABASE_URL="sqlite+aiosqlite:///:memory:",
    JWT_SECRET_KEY="test-secret-key-for-pytest-only-32b",
    USER_SERVICE_URL="http://user-service:8001",
    HOTEL_SERVICE_URL="http://hotel-service:8002",
    BOOKING_SERVICE_TOKEN="booking-service-test-token",
    HTTP_RETRIES="3",
    HTTP_BACKOFF="0",
    RECONCILE_INTERVAL_SECONDS="0",
    REMINDER_INTERVAL_SECONDS="0",
    WAITLIST_INTERVAL_SECONDS="0",
    SMTP_HOST="",
)

import re  # noqa: E402
import time  # noqa: E402
from datetime import date, timedelta  # noqa: E402

import jwt  # noqa: E402
import pytest  # noqa: E402
from httpx import ASGITransport, AsyncClient  # noqa: E402
from sqlalchemy.ext.asyncio import async_sessionmaker, create_async_engine  # noqa: E402
from sqlalchemy.pool import StaticPool  # noqa: E402

from app.api import routes  # noqa: E402
from app.db.base import Base  # noqa: E402
from app.db.session import get_session, get_session_maker  # noqa: E402
from app.main import app  # noqa: E402

SECRET = os.environ["JWT_SECRET_KEY"]
USER_URL = "http://user-service:8001"
HOTEL_URL = "http://hotel-service:8002"
CHECK_IN = date.today() + timedelta(days=10)
CHECK_OUT = CHECK_IN + timedelta(days=3)


def make_token(user_id=1, role="guest", token_type="access", exp_delta=600, secret=SECRET):
    payload = {
        "sub": str(user_id),
        "email": f"user{user_id}@example.com",
        "role": role,
        "type": token_type,
        "exp": int(time.time()) + exp_delta,
    }
    return jwt.encode(payload, secret, algorithm="HS256")


def auth(token=None, **kwargs) -> dict:
    return {"Authorization": f"Bearer {token or make_token(**kwargs)}"}


def user_json(user_id=1):
    return {
        "id": user_id,
        "email": f"user{user_id}@example.com",
        "first_name": "Aziz",
        "last_name": "Davlatov",
        "phone": "+992900000000",
        "role": "guest",
    }


def room_json(room_id=10, available=4, price=120.00):
    return {
        "id": room_id,
        "hotel_id": 5,
        "hotel_name": "Hyatt Regency Dushanbe",
        "city": "Dushanbe",
        "room_type": "standard",
        "price_per_night": price,
        "currency": "USD",
        "available_rooms": available,
    }


def booking_body(room_id=10, check_in=CHECK_IN, check_out=CHECK_OUT):
    return {
        "room_id": room_id,
        "check_in": check_in.isoformat(),
        "check_out": check_out.isoformat(),
    }


USER_RE = lambda user_id=1: re.compile(rf"{USER_URL}/users/{user_id}$")  # noqa: E731
ROOM_RE = lambda room_id=10: re.compile(rf"{HOTEL_URL}/rooms/{room_id}\?.*")  # noqa: E731
AVAIL_URL = lambda room_id=10: f"{HOTEL_URL}/rooms/{room_id}/availability"  # noqa: E731


@pytest.fixture
async def session_maker():
    engine = create_async_engine(
        "sqlite+aiosqlite:///:memory:",
        connect_args={"check_same_thread": False},
        poolclass=StaticPool,
    )
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
    yield async_sessionmaker(engine, expire_on_commit=False)
    await engine.dispose()


@pytest.fixture
def sent_emails(monkeypatch):
    sent = []

    async def fake_send(data, kind):
        sent.append((data, kind))
        return True

    monkeypatch.setattr(routes, "send_booking_email", fake_send)
    return sent


@pytest.fixture
async def client(session_maker, sent_emails):
    async def override_get_session():
        async with session_maker() as session:
            yield session

    app.dependency_overrides[get_session] = override_get_session
    app.dependency_overrides[get_session_maker] = lambda: session_maker
    transport = ASGITransport(app=app, raise_app_exceptions=False)
    async with AsyncClient(transport=transport, base_url="http://test") as ac:
        yield ac
    app.dependency_overrides.clear()


@pytest.fixture
def mock_happy_path(httpx_mock):
    """User есть, номер свободен, Hotel Service подтверждает занятие."""

    def setup(user_id=1, room_id=10, available=4, price=120.00):
        httpx_mock.add_response(method="GET", url=USER_RE(user_id), json=user_json(user_id))
        httpx_mock.add_response(
            method="GET", url=ROOM_RE(room_id), json=room_json(room_id, available, price)
        )
        httpx_mock.add_response(
            method="PATCH", url=AVAIL_URL(room_id), json=room_json(room_id, available - 1, price)
        )

    return setup


def assert_error(resp, status, code):
    assert resp.status_code == status, resp.text
    body = resp.json()
    assert set(body) == {"error"}
    assert body["error"]["code"] == code
    assert body["error"]["status"] == status
    assert body["error"]["message"]
