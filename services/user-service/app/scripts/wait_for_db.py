"""Ждёт, пока PostgreSQL начнёт принимать подключения (нужно при docker compose up,
когда контейнер сервиса стартует раньше базы).

Использование: python -m app.scripts.wait_for_db
Переменные: DB_WAIT_TIMEOUT (секунд, по умолчанию 60).
"""

import asyncio
import os
import sys
import time

from sqlalchemy import text
from sqlalchemy.ext.asyncio import create_async_engine

from app.core.config import settings


async def wait(timeout: float) -> bool:
    engine = create_async_engine(settings.database_url)
    deadline = time.monotonic() + timeout
    try:
        while True:
            try:
                async with engine.connect() as conn:
                    await conn.execute(text("SELECT 1"))
                print("База данных доступна")
                return True
            except Exception as exc:  # noqa: BLE001
                if time.monotonic() >= deadline:
                    print(f"База данных недоступна: {exc}", file=sys.stderr)
                    return False
                print("Ждём базу данных...")
                await asyncio.sleep(1)
    finally:
        await engine.dispose()


if __name__ == "__main__":
    ok = asyncio.run(wait(float(os.getenv("DB_WAIT_TIMEOUT", "60"))))
    sys.exit(0 if ok else 1)
