"""Ждёт, пока PostgreSQL начнёт принимать подключения.

Запуск: python -m app.wait_for_db (таймаут в DB_WAIT_TIMEOUT, по умолчанию 60 с).
"""

import asyncio
import os
import sys
import time

from sqlalchemy import text
from sqlalchemy.exc import SQLAlchemyError

from .db import engine


async def wait(timeout):
    deadline = time.monotonic() + timeout
    try:
        while True:
            try:
                async with engine.connect() as conn:
                    await conn.execute(text("SELECT 1"))
                print("База данных доступна")
                return True
            except (OSError, SQLAlchemyError) as exc:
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
