import httpx
import pytest

from app.main import app

pytestmark = pytest.mark.asyncio


def client():
    return httpx.AsyncClient(
        transport=httpx.ASGITransport(app=app, raise_app_exceptions=False),
        base_url="http://test",
    )


async def test_health():
    async with client() as api:
        response = await api.get("/health")
    assert response.status_code == 200
    assert response.json() == {"status": "ok"}


async def test_unknown_path_uses_common_error_code():
    async with client() as api:
        response = await api.get("/nope")
    assert response.status_code == 404
    assert response.json() == {
        "error": {"code": "NOT_FOUND", "message": "Not Found", "status": 404}
    }


async def test_cors_preflight():
    async with client() as api:
        response = await api.options(
            "/hotels",
            headers={
                "Origin": "http://localhost:3000",
                "Access-Control-Request-Method": "GET",
            },
        )
    assert response.status_code == 200
    assert response.headers["access-control-allow-origin"] in (
        "*",
        "http://localhost:3000",
    )
