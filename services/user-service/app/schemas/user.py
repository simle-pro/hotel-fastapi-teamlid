from pydantic import BaseModel, ConfigDict, EmailStr, Field, field_validator

from app.models.user import ManagerStatus, UserRole

PHONE_PATTERN = r"^\+?[0-9]{7,15}$"


def _check_password(value: str) -> str:
    # bcrypt учитывает только первые 72 байта пароля
    if len(value.encode("utf-8")) > 72:
        raise ValueError("Пароль не должен превышать 72 байта")
    return value


class UserCreate(BaseModel):
    email: EmailStr
    password: str = Field(min_length=8, max_length=72)
    first_name: str | None = Field(default=None, max_length=100)
    last_name: str | None = Field(default=None, max_length=100)
    phone: str | None = Field(default=None, pattern=PHONE_PATTERN)
    # Галочка «Я менеджер» при регистрации: создаётся заявка, её рассматривает администратор.
    as_manager: bool = False

    @field_validator("email")
    @classmethod
    def normalize_email(cls, value: str) -> str:
        return value.lower()

    _validate_password = field_validator("password")(_check_password)


class UserUpdate(BaseModel):
    """Все поля необязательны: обновляются только переданные.
    Поле role может менять только администратор."""

    first_name: str | None = Field(default=None, max_length=100)
    last_name: str | None = Field(default=None, max_length=100)
    phone: str | None = Field(default=None, pattern=PHONE_PATTERN)
    role: UserRole | None = None


class UserOut(BaseModel):
    """Контракт User Service (ТЗ, раздел 4.1)."""

    model_config = ConfigDict(from_attributes=True)

    id: int
    email: str
    first_name: str | None
    last_name: str | None
    phone: str | None
    role: UserRole


class UserProfile(UserOut):
    """Свой профиль: контракт 4.1 + статус заявки на роль менеджера (null — заявки не было).
    Отдаётся в /register, /users/me, PUT /users/{id} и в заявках; GET /users/{id} — строго 4.1."""

    manager_status: ManagerStatus | None = None
    email_verified: bool = False
    avatar_url: str | None = None


CODE_PATTERN = r"^[0-9]{6}$"


class CodeIn(BaseModel):
    code: str = Field(pattern=CODE_PATTERN, examples=["123456"])


class ForgotPassword(BaseModel):
    email: EmailStr


class ResetPassword(BaseModel):
    email: EmailStr
    code: str = Field(pattern=CODE_PATTERN, examples=["123456"])
    new_password: str = Field(min_length=8, max_length=72)

    _validate_password = field_validator("new_password")(_check_password)


class ChangePassword(BaseModel):
    current_password: str = Field(max_length=72)
    new_password: str = Field(min_length=8, max_length=72)

    _validate_password = field_validator("new_password")(_check_password)


class DeleteAccount(BaseModel):
    password: str = Field(max_length=72)


class Message(BaseModel):
    message: str
