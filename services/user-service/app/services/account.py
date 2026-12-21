"""Безопасность аккаунта: подтверждение email, сброс и смена пароля, удаление аккаунта.

Коды — 6 цифр, приходят письмом, живут `CODE_TTL_MINUTES`, дают `CODE_MAX_ATTEMPTS` попыток.
В базе хранится только SHA-256 кода (с id пользователя и секретом), а не сам код.
"""

import hashlib
import hmac
import secrets
from datetime import UTC, datetime, timedelta

from sqlalchemy import delete, select, update
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import settings
from app.core.errors import (
    AlreadyVerified,
    Forbidden,
    InvalidCode,
    TooManyRequests,
    WrongPassword,
)
from app.core.security import hash_password, verify_password
from app.models.user import CodePurpose, User, UserRole, VerificationCode


def _now() -> datetime:
    # В БД время хранится без часового пояса (UTC).
    return datetime.now(UTC).replace(tzinfo=None)


def _hash(user_id: int, purpose: CodePurpose, code: str) -> str:
    message = f"{user_id}:{purpose.value}:{code}".encode()
    return hmac.new(settings.jwt_secret_key.encode(), message, hashlib.sha256).hexdigest()


async def issue_code(session: AsyncSession, user: User, purpose: CodePurpose) -> str:
    """Создаёт новый код (старые того же назначения гасятся) и возвращает его для письма."""
    last = await session.scalar(
        select(VerificationCode)
        .where(VerificationCode.user_id == user.id, VerificationCode.purpose == purpose.value)
        .order_by(VerificationCode.id.desc())
        .limit(1)
    )
    if last is not None and not last.used:
        if _now() - last.created_at < timedelta(seconds=settings.code_resend_seconds):
            raise TooManyRequests()

    await session.execute(
        update(VerificationCode)
        .where(VerificationCode.user_id == user.id, VerificationCode.purpose == purpose.value)
        .values(used=True)
    )
    code = f"{secrets.randbelow(1_000_000):06d}"
    session.add(
        VerificationCode(
            user_id=user.id,
            purpose=purpose.value,
            code_hash=_hash(user.id, purpose, code),
            expires_at=_now() + timedelta(minutes=settings.code_ttl_minutes),
            created_at=_now(),
        )
    )
    await session.commit()
    return code


async def consume_code(session: AsyncSession, user: User, purpose: CodePurpose, code: str) -> None:
    """Проверяет код. Неверный ввод тратит попытку; после успеха код больше не действует."""
    row = await session.scalar(
        select(VerificationCode)
        .where(
            VerificationCode.user_id == user.id,
            VerificationCode.purpose == purpose.value,
            VerificationCode.used.is_(False),
        )
        .order_by(VerificationCode.id.desc())
        .limit(1)
    )
    if row is None or row.expires_at < _now() or row.attempts >= settings.code_max_attempts:
        raise InvalidCode()
    if not hmac.compare_digest(row.code_hash, _hash(user.id, purpose, code)):
        row.attempts += 1
        await session.commit()
        left = settings.code_max_attempts - row.attempts
        raise InvalidCode(
            f"Неверный код. Осталось попыток: {left}" if left > 0 else "Попытки закончились"
        )
    row.used = True
    await session.commit()


async def start_verification(session: AsyncSession, user: User) -> str:
    if user.email_verified:
        raise AlreadyVerified()
    return await issue_code(session, user, CodePurpose.VERIFY_EMAIL)


async def confirm_email(session: AsyncSession, user: User, code: str) -> User:
    if user.email_verified:
        raise AlreadyVerified()
    await consume_code(session, user, CodePurpose.VERIFY_EMAIL, code)
    user.email_verified = True
    await session.commit()
    await session.refresh(user)
    return user


async def reset_password(session: AsyncSession, user: User | None, code: str, new: str) -> None:
    if user is None:
        raise InvalidCode()
    await consume_code(session, user, CodePurpose.RESET_PASSWORD, code)
    user.hashed_password = hash_password(new)
    # Код пришёл на почту — значит, email настоящий.
    user.email_verified = True
    await session.commit()


async def change_password(session: AsyncSession, user: User, current: str, new: str) -> None:
    if not verify_password(current, user.hashed_password):
        raise WrongPassword("Текущий пароль неверный")
    user.hashed_password = hash_password(new)
    await session.commit()


async def delete_account(session: AsyncSession, user: User, password: str) -> None:
    if not verify_password(password, user.hashed_password):
        raise WrongPassword()
    if user.role == UserRole.ADMIN:
        raise Forbidden("Администратор не может удалить свой аккаунт")
    await session.execute(delete(VerificationCode).where(VerificationCode.user_id == user.id))
    await session.delete(user)
    await session.commit()
