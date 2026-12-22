from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    app_name: str = "Booking Service"

    # SQLite-файл создаётся сам (папка data/ рядом с сервисом)
    database_url: str = "sqlite+aiosqlite:///./data/bookings.db"

    # JWT выпускает только User Service, здесь подпись лишь проверяется общим секретом.
    jwt_secret_key: str = "change-me"
    jwt_algorithm: str = "HS256"

    # Адреса других сервисов. Внутри docker compose — по имени сервиса.
    user_service_url: str = "http://localhost:8001"
    hotel_service_url: str = "http://localhost:8002"
    # Сервисный токен для PATCH /rooms/{id}/availability Hotel Service.
    # Обязателен: без него Hotel Service отклонит каждое занятие номера (403 → 502).
    booking_service_token: str = Field(min_length=1)

    # Межсервисные HTTP-вызовы: тайм-аут и повторы при временных сбоях.
    http_timeout: float = Field(default=5.0, gt=0)
    http_retries: int = Field(default=3, ge=1, le=10)
    http_backoff: float = Field(default=0.3, ge=0)

    # Бронь в статусе pending старше этого срока считается «зависшей» и снимается фоновой задачей.
    pending_timeout_seconds: int = Field(default=120, ge=10)
    reconcile_interval_seconds: int = Field(default=30, ge=0)  # 0 — выключить фоновую задачу

    max_nights: int = Field(default=366, ge=1)

    # Напоминание «завтра заезд»: как часто проверять (0 — выключить).
    reminder_interval_seconds: int = Field(default=3600, ge=0)
    # Лист ожидания: как часто проверять, не освободился ли номер (0 — выключить).
    waitlist_interval_seconds: int = Field(default=300, ge=0)

    # Email-подтверждения (Этап 2). Пустой SMTP_HOST — письма не отправляются, только пишутся в лог.
    smtp_host: str = ""
    smtp_port: int = 2525
    smtp_user: str = ""
    smtp_password: str = ""
    smtp_from: str = "Hotel Booking <no-reply@hotel-booking.local>"
    smtp_starttls: bool = False
    smtp_use_tls: bool = False
    smtp_timeout: float = 10.0

    cors_origins: str = "*"

    @property
    def cors_origins_list(self) -> list[str]:
        return [o.strip() for o in self.cors_origins.split(",") if o.strip()]


settings = Settings()
