from app.core.config import settings
from tests.conftest import PASSWORD, auth, login, register

PNG = b"\x89PNG\r\n\x1a\n" + b"\x00" * 64


async def test_avatar_upload_replace_delete(client, tmp_path, monkeypatch):
    monkeypatch.setattr(settings, "avatar_dir", str(tmp_path))
    await register(client)
    token = (await login(client))["access_token"]

    resp = await client.put(
        "/users/me/avatar", content=PNG, headers={**auth(token), "Content-Type": "image/png"}
    )
    assert resp.status_code == 200, resp.text
    first = resp.json()["avatar_url"]
    assert first.startswith("/avatars/") and first.endswith(".png")

    file = await client.get(first)
    assert file.status_code == 200
    assert file.headers["content-type"] == "image/png"
    assert file.content == PNG

    me = await client.get("/users/me", headers=auth(token))
    assert me.json()["avatar_url"] == first

    # Замена: старый файл удаляется
    resp = await client.put(
        "/users/me/avatar", content=PNG, headers={**auth(token), "Content-Type": "image/png"}
    )
    second = resp.json()["avatar_url"]
    assert second != first
    assert (await client.get(first)).status_code == 404

    resp = await client.delete("/users/me/avatar", headers=auth(token))
    assert resp.status_code == 200
    assert resp.json()["avatar_url"] is None
    assert list(tmp_path.iterdir()) == []


async def test_avatar_rejects_bad_files(client, tmp_path, monkeypatch):
    monkeypatch.setattr(settings, "avatar_dir", str(tmp_path))
    await register(client)
    token = (await login(client, password=PASSWORD))["access_token"]

    resp = await client.put("/users/me/avatar", content=b"not an image", headers=auth(token))
    assert resp.status_code == 415
    assert resp.json()["error"]["code"] == "UNSUPPORTED_MEDIA"

    big = PNG + b"\x00" * (2 * 1024 * 1024)
    resp = await client.put("/users/me/avatar", content=big, headers=auth(token))
    assert resp.status_code == 413

    assert (await client.put("/users/me/avatar", content=PNG)).status_code == 401
    assert (await client.get("/avatars/../../etc/passwd")).status_code == 404
    assert (await client.get("/avatars/abc.png")).status_code == 404
