"""Создание администратора (или повышение существующего пользователя до admin).

Использование:
    python -m app.scripts.create_admin admin@example.com StrongPass123
"""

import asyncio
import sys

from app.db.session import SessionLocal, engine
from app.models.user import UserRole
from app.schemas.user import UserCreate
from app.services import users as user_service


async def main(email: str, password: str) -> None:
    async with SessionLocal() as session:
        user = await user_service.get_by_email(session, email)
        if user is None:
            user = await user_service.create_user(
                session, UserCreate(email=email, password=password), role=UserRole.ADMIN
            )
            print(f"Создан администратор id={user.id} email={user.email}")
        else:
            user.role = UserRole.ADMIN.value
            await session.commit()
            print(f"Пользователь id={user.id} {user.email} теперь admin")
    await engine.dispose()


if __name__ == "__main__":
    if len(sys.argv) != 3:
        print(__doc__)
        sys.exit(1)
    asyncio.run(main(sys.argv[1], sys.argv[2]))
