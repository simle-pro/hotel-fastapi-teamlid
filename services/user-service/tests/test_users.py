from tests.conftest import auth, login, make_admin, register
from tests.test_auth import assert_error


async def test_me_requires_auth(client):
    resp = await client.get("/users/me")
    assert_error(resp, 401, "NOT_AUTHENTICATED")


async def test_me_returns_profile(client):
    await register(client, first_name="Aziz")
    tokens = await login(client)
    resp = await client.get("/users/me", headers=auth(tokens["access_token"]))
    assert resp.status_code == 200
    assert resp.json()["first_name"] == "Aziz"


async def test_get_user_by_id_contract(client):
    await register(client, first_name="Aziz", last_name="Davlatov", phone="+992900000000")
    await register(client, email="other@example.com")
    token = (await login(client, "other@example.com"))["access_token"]
    resp = await client.get("/users/1", headers=auth(token))
    assert resp.status_code == 200
    assert set(resp.json()) == {"id", "email", "first_name", "last_name", "phone", "role"}


async def test_get_user_not_found(client):
    await register(client)
    token = (await login(client))["access_token"]
    resp = await client.get("/users/999", headers=auth(token))
    assert_error(resp, 404, "USER_NOT_FOUND")


async def test_update_own_profile(client):
    await register(client)
    token = (await login(client))["access_token"]
    resp = await client.put(
        "/users/1", json={"first_name": "New", "phone": "+992911111111"}, headers=auth(token)
    )
    assert resp.status_code == 200
    assert resp.json()["first_name"] == "New"
    assert resp.json()["phone"] == "+992911111111"


async def test_cannot_update_other_user(client):
    await register(client)
    await register(client, email="other@example.com")
    token = (await login(client, "other@example.com"))["access_token"]
    resp = await client.put("/users/1", json={"first_name": "Hack"}, headers=auth(token))
    assert_error(resp, 403, "FORBIDDEN")


async def test_guest_cannot_change_own_role(client):
    await register(client)
    token = (await login(client))["access_token"]
    resp = await client.put("/users/1", json={"role": "admin"}, headers=auth(token))
    assert_error(resp, 403, "FORBIDDEN")


async def test_admin_can_update_other_user_and_role(client, session_maker):
    await register(client, email="admin@example.com")
    await register(client)
    await make_admin(session_maker, 1)
    token = (await login(client, "admin@example.com"))["access_token"]
    resp = await client.put(
        "/users/2", json={"first_name": "Edited", "role": "admin"}, headers=auth(token)
    )
    assert resp.status_code == 200
    assert resp.json()["role"] == "admin"
    assert resp.json()["first_name"] == "Edited"


async def test_update_invalid_role(client):
    await register(client)
    token = (await login(client))["access_token"]
    resp = await client.put("/users/1", json={"role": "superuser"}, headers=auth(token))
    assert_error(resp, 422, "VALIDATION_ERROR")


async def test_unknown_route_uses_error_format(client):
    resp = await client.get("/nope")
    assert_error(resp, 404, "NOT_FOUND")


async def test_cors_preflight_allows_frontend(client):
    resp = await client.options(
        "/login",
        headers={
            "Origin": "http://localhost:5500",
            "Access-Control-Request-Method": "POST",
            "Access-Control-Request-Headers": "content-type,authorization",
        },
    )
    assert resp.status_code == 200
    assert resp.headers["access-control-allow-origin"] in ("*", "http://localhost:5500")


async def test_401_has_www_authenticate_header(client):
    resp = await client.get("/users/me")
    assert resp.headers.get("www-authenticate") == "Bearer"


async def test_health(client):
    resp = await client.get("/health")
    assert resp.json() == {"status": "ok"}
