from tests.conftest import auth, login, make_admin, register
from tests.test_auth import assert_error


async def _admin_token(client, session_maker) -> str:
    resp = await register(client, email="admin@example.com")
    await make_admin(session_maker, resp.json()["id"])
    return (await login(client, "admin@example.com"))["access_token"]


async def test_register_as_manager_creates_pending_request(client):
    resp = await register(client, email="seller@example.com", as_manager=True)
    assert resp.status_code == 201
    assert resp.json()["role"] == "guest"
    assert resp.json()["manager_status"] == "pending"


async def test_plain_registration_has_no_request(client):
    resp = await register(client)
    assert resp.json()["manager_status"] is None


async def test_admin_sees_and_approves_request(client, session_maker):
    token = await _admin_token(client, session_maker)
    seller = (await register(client, email="seller@example.com", as_manager=True)).json()

    pending = await client.get("/manager-requests", headers=auth(token))
    assert [u["email"] for u in pending.json()] == ["seller@example.com"]

    resp = await client.post(f"/manager-requests/{seller['id']}/approve", headers=auth(token))
    assert resp.status_code == 200
    assert resp.json()["role"] == "manager"
    assert resp.json()["manager_status"] == "approved"
    assert (await client.get("/manager-requests", headers=auth(token))).json() == []

    # Новый токен (логин или refresh) уже содержит роль manager
    tokens = await login(client, "seller@example.com")
    me = await client.get("/users/me", headers=auth(tokens["access_token"]))
    assert me.json()["role"] == "manager"

    again = await client.post(f"/manager-requests/{seller['id']}/approve", headers=auth(token))
    assert_error(again, 409, "MANAGER_REQUEST_CONFLICT")


async def test_admin_rejects_and_user_can_apply_again(client, session_maker):
    token = await _admin_token(client, session_maker)
    seller = (await register(client, email="seller@example.com", as_manager=True)).json()

    resp = await client.post(f"/manager-requests/{seller['id']}/reject", headers=auth(token))
    assert resp.json()["role"] == "guest"
    assert resp.json()["manager_status"] == "rejected"
    rejected = await client.get("/manager-requests?status=rejected", headers=auth(token))
    assert len(rejected.json()) == 1

    user_token = (await login(client, "seller@example.com"))["access_token"]
    again = await client.post("/users/me/manager-request", headers=auth(user_token))
    assert again.status_code == 200
    assert again.json()["manager_status"] == "pending"
    twice = await client.post("/users/me/manager-request", headers=auth(user_token))
    assert_error(twice, 409, "MANAGER_REQUEST_CONFLICT")


async def test_guest_cannot_manage_requests(client):
    seller = (await register(client, email="seller@example.com", as_manager=True)).json()
    await register(client)
    token = (await login(client))["access_token"]
    assert_error(await client.get("/manager-requests", headers=auth(token)), 403, "FORBIDDEN")
    resp = await client.post(f"/manager-requests/{seller['id']}/approve", headers=auth(token))
    assert_error(resp, 403, "FORBIDDEN")


async def test_decide_unknown_user(client, session_maker):
    token = await _admin_token(client, session_maker)
    resp = await client.post("/manager-requests/999/approve", headers=auth(token))
    assert_error(resp, 404, "USER_NOT_FOUND")


async def test_manager_cannot_apply_again(client, session_maker):
    token = await _admin_token(client, session_maker)
    seller = (await register(client, email="seller@example.com", as_manager=True)).json()
    await client.post(f"/manager-requests/{seller['id']}/approve", headers=auth(token))
    user_token = (await login(client, "seller@example.com"))["access_token"]
    resp = await client.post("/users/me/manager-request", headers=auth(user_token))
    assert_error(resp, 409, "MANAGER_REQUEST_CONFLICT")


async def test_admin_notification_email(monkeypatch):
    from app.core.config import settings
    from app.services import notifications

    sent = []

    async def fake_send(message, **kwargs):
        sent.append((message["To"], message["Subject"]))

    monkeypatch.setattr(settings, "smtp_host", "mailpit")
    monkeypatch.setattr(notifications.aiosmtplib, "send", fake_send)
    await notifications.notify_admin_new_request("s@example.com", "Ali", None)
    await notifications.notify_user_decision("s@example.com", True)
    await notifications.notify_user_decision("use1", True)  # не email — пропускается
    assert sent == [
        (settings.admin_notify_email, "Новая заявка менеджера"),
        ("s@example.com", "Заявка менеджера одобрена"),
    ]
