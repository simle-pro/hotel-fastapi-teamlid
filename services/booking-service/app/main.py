import asyncio
import contextlib
import logging
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager
from datetime import UTC, datetime

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.api.extras import chat_router, loyalty_router, promo_router, waitlist_router, ws_router
from app.api.routes import router
from app.core.config import settings
from app.core.errors import register_error_handlers
from app.db.session import SessionLocal, engine
from app.services.bookings import due_reminders, reconcile_pending
from app.services.clients import close_http_client
from app.services.email import BookingEmail, send_booking_email
from app.services.waitlist import notify_free_rooms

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


async def send_reminders() -> int:
    """Письмо «завтра заезд» по каждой подходящей брони — один раз."""
    sent = 0
    async with SessionLocal() as session:
        for booking in await due_reminders(session):
            await send_booking_email(BookingEmail.from_booking(booking), "reminder")
            booking.reminder_sent_at = datetime.now(UTC)
            sent += 1
        await session.commit()
    return sent


async def _reminder_loop() -> None:
    while True:
        try:
            count = await send_reminders()
            if count:
                logger.info("Отправлено напоминаний о заезде: %d", count)
        except Exception:  # noqa: BLE001 — фоновая задача не должна умирать
            logger.exception("Ошибка отправки напоминаний")
        await asyncio.sleep(settings.reminder_interval_seconds)


async def _waitlist_loop() -> None:
    """Лист ожидания: номер мог освободиться и без отмены (менеджер добавил номера)."""
    while True:
        await asyncio.sleep(settings.waitlist_interval_seconds)
        try:
            freed = await notify_free_rooms(SessionLocal)
            if freed:
                logger.info("Лист ожидания: написали %d гостям", freed)
        except Exception:  # noqa: BLE001 — фоновая задача не должна умирать
            logger.exception("Ошибка проверки листа ожидания")


@asynccontextmanager
async def lifespan(_: FastAPI) -> AsyncIterator[None]:
    tasks = []
    if settings.reconcile_interval_seconds > 0:
        tasks.append(asyncio.create_task(_reconcile_loop()))
    if settings.reminder_interval_seconds > 0:
        tasks.append(asyncio.create_task(_reminder_loop()))
    if settings.waitlist_interval_seconds > 0:
        tasks.append(asyncio.create_task(_waitlist_loop()))
    yield
    for task in tasks:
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
app.include_router(promo_router)
app.include_router(loyalty_router)
app.include_router(waitlist_router)
app.include_router(chat_router)
app.include_router(ws_router)


@app.get("/health", tags=["system"])
async def health() -> dict[str, str]:
    return {"status": "ok"}
