"""Подтверждение email, сброс и смена пароля, удаление аккаунта."""

import pytest

from app.services import notifications
from tests.conftest import PASSWORD, auth, login, make_admin, register

NEW_PASSWORD = "NewSecret456!"


@pytest.fixture
def codes(monkeypatch):
    """Перехватывает письма с кодами: [(email, purpose, code), ...]."""
    sent = []

    async def fake_send_code(email, purpose, code):
        sent.append((email, purpose, code))

    monkeypatch.setattr(notifications, "send_code", fake_send_code)
    return sent


def last_code(codes, purpose):
    return [c for _, p, c in codes if p == purpose][-1]


async def test_register_sends_code_and_verify(client, codes):
    user = (await register(client)).json()
    assert user["email_verified"] is False
    assert codes[-1][:2] == ("user@example.com", "verify_email")

    token = (await login(client))["access_token"]
    wrong = "000000" if last_code(codes, "verify_email") != "000000" else "111111"
    resp = await client.post("/users/me/verify-email", json={"code": wrong}, headers=auth(token))
    assert resp.status_code == 400
    assert resp.json()["error"]["code"] == "INVALID_CODE"

    code = last_code(codes, "verify_email")
    resp = await client.post("/users/me/verify-email", json={"code": code}, headers=auth(token))
    assert resp.status_code == 200, resp.text
    assert resp.json()["email_verified"] is True
    me = (await client.get("/users/me", headers=auth(token))).json()
    assert me["email_verified"] is True

    again = await client.post("/users/me/verify-email/send", headers=auth(token))
    assert again.status_code == 409


async def test_resend_is_rate_limited(client, codes):
    await register(client)
    token = (await login(client))["access_token"]
    resp = await client.post("/users/me/verify-email/send", headers=auth(token))
    assert resp.status_code == 429
    assert resp.json()["error"]["code"] == "TOO_MANY_REQUESTS"


async def test_code_attempts_are_limited(client, codes):
    await register(client)
    token = (await login(client))["access_token"]
    code = last_code(codes, "verify_email")
    wrong = "000000" if code != "000000" else "111111"
    for _ in range(5):
        await client.post("/users/me/verify-email", json={"code": wrong}, headers=auth(token))
    resp = await client.post("/users/me/verify-email", json={"code": code}, headers=auth(token))
    assert resp.status_code == 400


async def test_forgot_and_reset_password(client, codes):
    await register(client)
    resp = await client.post("/password/forgot", json={"email": "USER@example.com"})
    assert resp.status_code == 200
    unknown = await client.post("/password/forgot", json={"email": "nobody@example.com"})
    assert unknown.json() == resp.json()  # нельзя узнать, есть ли такой email

    code = last_code(codes, "reset_password")
    body = {"email": "user@example.com", "code": code, "new_password": NEW_PASSWORD}
    resp = await client.post("/password/reset", json=body)
    assert resp.status_code == 200, resp.text

    old = await client.post("/login", json={"email": "user@example.com", "password": PASSWORD})
    assert old.status_code == 401
    token = (await login(client, password=NEW_PASSWORD))["access_token"]
    me = (await client.get("/users/me", headers=auth(token))).json()
    assert me["email_verified"] is True

    reused = await client.post("/password/reset", json=body)
    assert reused.status_code == 400


async def test_reset_unknown_email(client, codes):
    body = {"email": "nobody@example.com", "code": "123456", "new_password": NEW_PASSWORD}
    assert (await client.post("/password/reset", json=body)).status_code == 400


async def test_change_password(client, codes):
    await register(client)
    token = (await login(client))["access_token"]
    bad = await client.post(
        "/users/me/password",
        json={"current_password": "wrong-pass", "new_password": NEW_PASSWORD},
        headers=auth(token),
    )
    assert bad.status_code == 400
    assert bad.json()["error"]["code"] == "WRONG_PASSWORD"
    ok = await client.post(
        "/users/me/password",
        json={"current_password": PASSWORD, "new_password": NEW_PASSWORD},
        headers=auth(token),
    )
    assert ok.status_code == 200
    await login(client, password=NEW_PASSWORD)


async def test_delete_account(client, codes):
    user = (await register(client)).json()
    token = (await login(client))["access_token"]
    bad = await client.post("/users/me/delete", json={"password": "nope-nope"}, headers=auth(token))
    assert bad.status_code == 400
    resp = await client.post("/users/me/delete", json={"password": PASSWORD}, headers=auth(token))
    assert resp.status_code == 204
    assert (await client.get("/users/me", headers=auth(token))).status_code == 401
    # Email снова свободен.
    again = await register(client)
    assert again.status_code == 201, again.text
    assert user["email"] == again.json()["email"]


async def test_admin_cannot_delete_self(client, session_maker, codes):
    user = (await register(client)).json()
    await make_admin(session_maker, user["id"])
    token = (await login(client))["access_token"]
    resp = await client.post("/users/me/delete", json={"password": PASSWORD}, headers=auth(token))
    assert resp.status_code == 403
