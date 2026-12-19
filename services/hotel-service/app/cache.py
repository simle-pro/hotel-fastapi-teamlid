import asyncio
import logging
from uuid import uuid4

import asyncpg
from redis.asyncio import Redis
from redis.exceptions import RedisError
from sqlalchemy import text
from sqlalchemy.engine import make_url

from .config import settings

log = logging.getLogger(__name__)
client = (
    Redis.from_url(
        settings.redis_url,
        decode_responses=True,
        socket_timeout=1,
        socket_connect_timeout=1,
    )
    if settings.redis_url
    else None
)
CHANNEL = "hotel_catalog_changed"


class CatalogListener:
    """Each worker reads its own Redis keys while subscribed to database changes."""

    def __init__(self):
        self.connection = None
        self.lock = asyncio.Lock()
        self.version = uuid4().hex

    def invalidate(self):
        self.version = uuid4().hex

    def changed(self, connection, pid, channel, payload):
        self.invalidate()

    def is_current(self, version):
        return (
            self.connection is not None
            and not self.connection.is_closed()
            and self.version == version
        )

    async def generation(self):
        if self.connection is not None and not self.connection.is_closed():
            return self.version
        async with self.lock:
            if self.connection is None or self.connection.is_closed():
                url = make_url(settings.database_url).set(drivername="postgresql")
                connection = None
                try:
                    connection = await asyncpg.connect(
                        url.render_as_string(hide_password=False), timeout=2
                    )
                    await connection.add_listener(CHANNEL, self.changed)
                except (
                    OSError,
                    TimeoutError,
                    asyncpg.PostgresError,
                    asyncpg.InterfaceError,
                ):
                    if connection is not None:
                        connection.terminate()
                    log.warning(
                        "Подписка на изменения каталога недоступна", exc_info=True
                    )
                    return None
                self.connection = connection
                self.invalidate()
            return self.version

    async def close(self):
        if self.connection is not None:
            await self.connection.close()
            self.connection = None


listener = CatalogListener()


async def commit_catalog(db):
    # PostgreSQL delivers this notification only if the catalog transaction commits.
    await db.execute(text("SELECT pg_notify(:channel, '')"), {"channel": CHANNEL})
    await db.commit()
    listener.invalidate()


async def command(method, *args, **kwargs):
    if client is None:
        return None
    try:
        return await getattr(client, method)(*args, **kwargs)
    except RedisError:
        log.warning("Кэш поиска недоступен")
        return None
