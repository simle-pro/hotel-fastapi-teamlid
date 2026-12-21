"""Создание администратора (или обновление существующего: роль admin и новый пароль).

Логин может быть любым (не обязательно email), пароль — любой непустой:
это служебная учётная запись, обычные правила регистрации к ней не применяются.

Использование:
    python -m app.scripts.create_admin use1 1234566
"""

import asyncio
import sys

from app.core.security import hash_password
from app.db.session import SessionLocal, engine
from app.models.user import User, UserRole
from app.services import users as user_service


async def main(login: str, password: str) -> None:
    login = login.strip().lower()
    async with SessionLocal() as session:
        user = await user_service.get_by_email(session, login)
        if user is None:
            user = User(
                email=login,
                hashed_password=hash_password(password),
                role=UserRole.ADMIN,
                email_verified=True,
            )
            session.add(user)
            await session.commit()
            print(f"Создан администратор id={user.id} логин={user.email}")
        else:
            user.role = UserRole.ADMIN.value
            user.email_verified = True
            user.hashed_password = hash_password(password)
            await session.commit()
            print(f"Администратор id={user.id} {user.email} обновлён")
    await engine.dispose()


if __name__ == "__main__":
    if len(sys.argv) != 3 or not sys.argv[1].strip() or not sys.argv[2]:
        print(__doc__)
        sys.exit(1)
    asyncio.run(main(sys.argv[1], sys.argv[2]))
