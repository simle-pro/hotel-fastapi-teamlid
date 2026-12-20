import os

# Значения по умолчанию, чтобы `pytest` запускался без .env.
# Каждый тест с базой создаёт свой временный SQLite-файл (см. фикстуру api).
os.environ.setdefault("DATABASE_URL", "sqlite+aiosqlite:///:memory:")
os.environ.setdefault("JWT_SECRET_KEY", "hotel-test-secret-key-0123456789abcdef")
os.environ.setdefault("BOOKING_SERVICE_TOKEN", "booking-service-test-token")
