import logging
from uuid import uuid4

from redis.asyncio import Redis
from redis.exceptions import RedisError
from .config import settings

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
VERSION = "hotel:search:version"


async def command(method, *args, **kwargs):
    if client is None:
        return None
    try:
        return await getattr(client, method)(*args, **kwargs)
    except RedisError:
        logging.getLogger(__name__).warning("Кэш поиска недоступен")
        return None


async def generation():
    value = await command("get", VERSION)
    if value is None and client is not None:
        await command("set", VERSION, uuid4().hex, nx=True)
        value = await command("get", VERSION)
    return value


async def invalidate():
    await command("set", VERSION, uuid4().hex)
