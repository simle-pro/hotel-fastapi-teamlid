from pydantic import BaseModel, Field, field_validator


class LoginRequest(BaseModel):
    # Email пользователя или логин администратора (например, use1).
    # Не EmailStr: администратор создаётся при старте и может иметь короткий логин.
    email: str = Field(min_length=1, max_length=255)
    password: str = Field(min_length=1)

    @field_validator("email")
    @classmethod
    def normalize_email(cls, value: str) -> str:
        return value.strip().lower()


class RefreshRequest(BaseModel):
    refresh_token: str


class TokenPair(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"
