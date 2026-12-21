from pydantic import Field, SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")
    # SQLite-файл создаётся сам (папка data/ рядом с сервисом)
    database_url: str = "sqlite+aiosqlite:///./data/hotels.db"
    jwt_secret_key: SecretStr = Field(min_length=1)
    booking_service_token: SecretStr = Field(min_length=1)
    redis_url: str | None = None
    search_ttl: int = Field(default=60, ge=1)
    # Адреса фронтенда через запятую; "*" разрешает всем
    cors_origins: str = "*"
    # Папка для фото, загруженных с диска (рядом с базой, в compose — тот же volume)
    media_dir: str = "./data/media"

    @property
    def cors_origins_list(self):
        return [o.strip() for o in self.cors_origins.split(",") if o.strip()]


settings = Settings()
