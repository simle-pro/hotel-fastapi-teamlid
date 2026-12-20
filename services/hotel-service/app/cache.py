import logging
from uuid import uuid4

from redis.asyncio import Redis
from redis.exceptions import RedisError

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


class CatalogVersion:
    """Версия ключей кэша поиска.

    Новая версия создаётся при старте процесса и после каждого изменения каталога,
    поэтому старые ключи больше не читаются (и удаляются из Redis по TTL).
    Версия меняется в памяти, а не в Redis, так что сбой Redis в момент изменения
    не оставляет в выдаче устаревших данных. Сервис работает в одном процессе uvicorn.
    """

    def __init__(self):
        self.value = uuid4().hex

    def invalidate(self):
        self.value = uuid4().hex


version = CatalogVersion()


async def commit_catalog(db):
    await db.commit()
    version.invalidate()


async def command(method, *args, **kwargs):
    if client is None:
        return None
    try:
        return await getattr(client, method)(*args, **kwargs)
    except RedisError:
        log.warning("Кэш поиска недоступен")
        return None
