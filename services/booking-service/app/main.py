import asyncio
import contextlib
import logging
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.api.routes import router
from app.core.config import settings
from app.core.errors import register_error_handlers
from app.db.session import SessionLocal, engine
from app.services.bookings import reconcile_pending
from app.services.clients import close_http_client

logging.basicConfig(level=logging.INFO, format="%(levelname)s [%(name)s] %(message)s")
logger = logging.getLogger(__name__)


async def _reconcile_loop() -> None:
    while True:
        await asyncio.sleep(settings.reconcile_interval_seconds)
        try:
            count = await reconcile_pending(SessionLocal)
            if count:
                logger.info("Снято зависших броней: %d", count)
        except Exception:  # noqa: BLE001 — фоновая задача не должна умирать
            logger.exception("Ошибка фоновой сверки броней")


@asynccontextmanager
async def lifespan(_: FastAPI) -> AsyncIterator[None]:
    task = None
    if settings.reconcile_interval_seconds > 0:
        task = asyncio.create_task(_reconcile_loop())
    yield
    if task is not None:
        task.cancel()
        with contextlib.suppress(asyncio.CancelledError):
            await task
    await close_http_client()
    await engine.dispose()


app = FastAPI(
    title=settings.app_name,
    version="1.0.0",
    description=(
        "Создание, просмотр и отмена бронирований. Проверяет пользователя в User Service "
        "и атомарно занимает номер в Hotel Service; отправляет email-подтверждения."
    ),
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.cors_origins_list,
    allow_methods=["*"],
    allow_headers=["*"],
)

register_error_handlers(app)
app.include_router(router)


@app.get("/health", tags=["system"])
async def health() -> dict[str, str]:
    return {"status": "ok"}
