from fastapi import FastAPI

from app.api.routes import router
from app.core.config import settings
from app.core.errors import register_error_handlers

app = FastAPI(
    title=settings.app_name,
    version="1.0.0",
    description="Регистрация, аутентификация (JWT) и профили пользователей.",
)

register_error_handlers(app)
app.include_router(router)


@app.get("/health", tags=["system"])
async def health() -> dict[str, str]:
    return {"status": "ok"}
