"""Фото отелей, загруженные с диска.

Файл приходит «как есть» в теле запроса (Content-Type: image/jpeg|png|webp) — без multipart,
чтобы не тянуть лишнюю зависимость. Сохраняется в data/media (в compose это volume) под
случайным именем, а в отель записывается ссылка вида /media/<имя> — как обычная ссылка на фото.
"""

import secrets
from pathlib import Path

from .config import settings

# Формат определяем по первым байтам файла, а не по заголовку клиента.
SIGNATURES = {
    b"\xff\xd8\xff": "jpg",
    b"\x89PNG\r\n\x1a\n": "png",
}
MAX_BYTES = 5 * 1024 * 1024
NAME_LENGTH = 32  # secrets.token_hex(16)
MEDIA_TYPES = {"jpg": "image/jpeg", "png": "image/png", "webp": "image/webp"}


def media_dir() -> Path:
    path = Path(settings.media_dir)
    path.mkdir(parents=True, exist_ok=True)
    return path


def detect(data: bytes) -> str | None:
    for signature, ext in SIGNATURES.items():
        if data.startswith(signature):
            return ext
    if data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return "webp"
    return None


def save(data: bytes, ext: str) -> str:
    name = f"{secrets.token_hex(16)}.{ext}"
    (media_dir() / name).write_bytes(data)
    return name


def resolve(name: str) -> Path | None:
    """Путь к файлу по имени из ссылки; None — если имя не наше (защита от ../)."""
    stem, _, ext = name.partition(".")
    if (
        len(stem) != NAME_LENGTH
        or ext not in MEDIA_TYPES
        or not all(c in "0123456789abcdef" for c in stem)
    ):
        return None
    path = media_dir() / name
    return path if path.is_file() else None
