"""Создаёт .env из .env.example и генерирует случайные ключи.

Запуск из корня проекта:  python make_env.py
Пустые JWT_SECRET_KEY и BOOKING_SERVICE_TOKEN заполняются случайными значениями.
Уже существующий .env не перезаписывается (чтобы не сменить ключи у работающей системы).
"""

import secrets
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent
GENERATED = ("JWT_SECRET_KEY", "BOOKING_SERVICE_TOKEN")


def main() -> int:
    target = ROOT / ".env"
    if target.exists():
        print(".env уже есть — оставляю как есть. Удалите его, если нужно создать заново.")
        return 0

    lines = []
    for line in (ROOT / ".env.example").read_text(encoding="utf-8").splitlines():
        key, sep, value = line.partition("=")
        if sep and key.strip() in GENERATED and not value.strip():
            line = f"{key.strip()}={secrets.token_hex(32)}"
        lines.append(line)

    target.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(".env создан, ключи сгенерированы. Запуск: docker compose up --build -d")
    return 0


if __name__ == "__main__":
    sys.exit(main())
