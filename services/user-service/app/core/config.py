from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    app_name: str = "User Service"

    # SQLite-файл создаётся сам (папка data/ рядом с сервисом)
    database_url: str = "sqlite+aiosqlite:///./data/users.db"

    jwt_secret_key: str = "change-me"
    jwt_algorithm: str = "HS256"
    access_token_expire_minutes: int = 30
    refresh_token_expire_days: int = 7

    # Через запятую, например: http://localhost:3000,http://localhost:5500
    # "*" — разрешить всем (удобно для учебного фронтенда)
    cors_origins: str = "*"

    @property
    def cors_origins_list(self) -> list[str]:
        return [o.strip() for o in self.cors_origins.split(",") if o.strip()]


settings = Settings()
