import jwt

from tests.conftest import PASSWORD, auth, login, register


def assert_error(resp, status: int, code: str) -> None:
    assert resp.status_code == status, resp.text
    body = resp.json()
    assert set(body) == {"error"}
    assert body["error"]["code"] == code
    assert body["error"]["status"] == status
    assert isinstance(body["error"]["message"], str)


async def test_register_returns_contract(client):
    resp = await register(client, first_name="Aziz", last_name="Davlatov", phone="+992900000000")
    assert resp.status_code == 201
    assert resp.json() == {
        "id": 1,
        "email": "user@example.com",
        "first_name": "Aziz",
        "last_name": "Davlatov",
        "phone": "+992900000000",
        "role": "guest",
        "manager_status": None,
        "email_verified": False,
        "avatar_url": None,
    }


async def test_register_never_returns_password(client):
    body = (await register(client)).json()
    assert "password" not in body
    assert "hashed_password" not in body


async def test_password_is_hashed(client, session_maker):
    from app.models.user import User

    await register(client)
    async with session_maker() as session:
        user = await session.get(User, 1)
    assert user.hashed_password != PASSWORD
    assert user.hashed_password.startswith("$2")


async def test_register_duplicate_email_409(client):
    await register(client)
    resp = await register(client, email="USER@example.com")
    assert_error(resp, 409, "EMAIL_ALREADY_EXISTS")


async def test_register_validation_error_format(client):
    resp = await register(client, email="not-an-email", password="123")
    assert_error(resp, 422, "VALIDATION_ERROR")


async def test_login_returns_tokens_with_contract_payload(client):
    await register(client)
    tokens = await login(client)
    assert tokens["token_type"] == "bearer"
    payload = jwt.decode(
        tokens["access_token"], "test-secret-key-for-pytest-only-32b", algorithms=["HS256"]
    )
    assert payload["sub"] == "1"
    assert payload["email"] == "user@example.com"
    assert payload["role"] == "guest"
    assert payload["type"] == "access"
    assert "exp" in payload


async def test_login_wrong_password(client):
    await register(client)
    resp = await client.post("/login", json={"email": "user@example.com", "password": "wrong-pass"})
    assert_error(resp, 401, "INVALID_CREDENTIALS")


async def test_login_unknown_email(client):
    resp = await client.post("/login", json={"email": "nobody@example.com", "password": PASSWORD})
    assert_error(resp, 401, "INVALID_CREDENTIALS")


async def test_refresh_issues_new_tokens(client):
    await register(client)
    tokens = await login(client)
    resp = await client.post("/refresh", json={"refresh_token": tokens["refresh_token"]})
    assert resp.status_code == 200
    new_access = resp.json()["access_token"]
    me = await client.get("/users/me", headers=auth(new_access))
    assert me.status_code == 200


async def test_refresh_rejects_access_token(client):
    await register(client)
    tokens = await login(client)
    resp = await client.post("/refresh", json={"refresh_token": tokens["access_token"]})
    assert_error(resp, 401, "INVALID_TOKEN")


async def test_access_endpoint_rejects_refresh_token(client):
    await register(client)
    tokens = await login(client)
    resp = await client.get("/users/me", headers=auth(tokens["refresh_token"]))
    assert_error(resp, 401, "INVALID_TOKEN")


async def test_expired_token(client):
    await register(client)
    expired = jwt.encode(
        {"sub": "1", "email": "user@example.com", "role": "guest", "type": "access", "exp": 1},
        "test-secret-key-for-pytest-only-32b",
        algorithm="HS256",
    )
    resp = await client.get("/users/me", headers=auth(expired))
    assert_error(resp, 401, "TOKEN_EXPIRED")


async def test_token_with_wrong_secret(client):
    await register(client)
    forged = jwt.encode(
        {"sub": "1", "role": "admin", "type": "access", "exp": 9999999999},
        "another-secret-key-for-pytest-32bytes",
        algorithm="HS256",
    )
    resp = await client.get("/users/me", headers=auth(forged))
    assert_error(resp, 401, "INVALID_TOKEN")


async def test_admin_with_short_login_can_sign_in(client, session_maker):
    from app.core.security import hash_password
    from app.models.user import User

    async with session_maker() as session:
        session.add(User(email="use1", hashed_password=hash_password("1234566"), role="admin"))
        await session.commit()
    resp = await client.post("/login", json={"email": "USE1", "password": "1234566"})
    assert resp.status_code == 200
    payload = jwt.decode(resp.json()["access_token"], options={"verify_signature": False})
    assert payload["role"] == "admin"


async def test_register_still_requires_real_email_and_long_password(client):
    resp = await register(client, email="use2", password="1234566")
    assert_error(resp, 422, "VALIDATION_ERROR")


async def test_login_empty_fields(client):
    resp = await client.post("/login", json={"email": "", "password": ""})
    assert_error(resp, 422, "VALIDATION_ERROR")
