from pydantic import Field, SecretStr
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")
    database_url: str
    jwt_secret_key: SecretStr = Field(min_length=1)
    booking_service_token: SecretStr = Field(min_length=1)
    redis_url: str | None = None
    search_ttl: int = Field(default=60, ge=1)
    # Адреса фронтенда через запятую; "*" разрешает всем
    cors_origins: str = "*"

    @property
    def cors_origins_list(self):
        return [o.strip() for o in self.cors_origins.split(",") if o.strip()]


settings = Settings()
