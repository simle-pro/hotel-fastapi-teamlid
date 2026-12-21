from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    app_name: str = "User Service"

    # SQLite-файл создаётся сам (папка data/ рядом с сервисом)
    database_url: str = "sqlite+aiosqlite:///./data/users.db"
    # Аватары пользователей (файлы с диска)
    avatar_dir: str = "./data/avatars"

    jwt_secret_key: str = "change-me"
    jwt_algorithm: str = "HS256"
    access_token_expire_minutes: int = 30
    refresh_token_expire_days: int = 7

    # Письма (заявки менеджеров). Пустой SMTP_HOST — письма только пишутся в лог.
    smtp_host: str = ""
    smtp_port: int = 1025
    smtp_user: str = ""
    smtp_password: str = ""
    smtp_starttls: bool = False
    smtp_from: str = "Hotel Booking <no-reply@hotel-booking.local>"
    # Куда отправлять уведомления о новых заявках менеджеров
    admin_notify_email: str = "admin@hotel-booking.local"

    # Коды из писем: подтверждение email и сброс пароля
    code_ttl_minutes: int = 15
    code_max_attempts: int = 5
    code_resend_seconds: int = 60

    # Через запятую, например: http://localhost:3000,http://localhost:5500
    # "*" — разрешить всем (удобно для учебного фронтенда)
    cors_origins: str = "*"

    @property
    def cors_origins_list(self) -> list[str]:
        return [o.strip() for o in self.cors_origins.split(",") if o.strip()]


settings = Settings()
