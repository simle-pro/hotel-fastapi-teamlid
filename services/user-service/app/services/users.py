from sqlalchemy import select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.errors import (
    EmailAlreadyExists,
    Forbidden,
    InvalidCredentials,
    ManagerRequestConflict,
    UserNotFound,
)
from app.core.security import DUMMY_HASH, hash_password, verify_password
from app.models.user import ManagerStatus, User, UserRole
from app.schemas.user import UserCreate, UserUpdate


async def get_by_id(session: AsyncSession, user_id: int) -> User | None:
    return await session.get(User, user_id)


async def get_by_email(session: AsyncSession, email: str) -> User | None:
    result = await session.execute(select(User).where(User.email == email.lower()))
    return result.scalar_one_or_none()


async def get_or_404(session: AsyncSession, user_id: int) -> User:
    user = await get_by_id(session, user_id)
    if user is None:
        raise UserNotFound()
    return user


async def create_user(
    session: AsyncSession, data: UserCreate, role: UserRole = UserRole.GUEST
) -> User:
    if await get_by_email(session, data.email) is not None:
        raise EmailAlreadyExists()

    user = User(
        email=data.email.lower(),
        hashed_password=hash_password(data.password),
        first_name=data.first_name,
        last_name=data.last_name,
        phone=data.phone,
        role=role.value,
        manager_status=ManagerStatus.PENDING.value if data.as_manager else None,
    )
    session.add(user)
    try:
        await session.commit()
    except IntegrityError as exc:  # параллельная регистрация с тем же email
        await session.rollback()
        raise EmailAlreadyExists() from exc
    await session.refresh(user)
    return user


async def authenticate(session: AsyncSession, email: str, password: str) -> User:
    user = await get_by_email(session, email)
    if user is None:
        # проверяем пароль против фиктивного хеша, чтобы время ответа
        # не выдавало, зарегистрирован ли email
        verify_password(password, DUMMY_HASH)
        raise InvalidCredentials()
    if not verify_password(password, user.hashed_password):
        raise InvalidCredentials()
    return user


async def update_user(session: AsyncSession, target: User, data: UserUpdate, actor: User) -> User:
    is_admin = actor.role == UserRole.ADMIN
    if target.id != actor.id and not is_admin:
        raise Forbidden("Можно изменять только свой профиль")

    changes = data.model_dump(exclude_unset=True)
    if "role" in changes:
        if not is_admin:
            raise Forbidden("Изменять роль может только администратор")
        if changes["role"] is None:
            changes.pop("role")
        else:
            changes["role"] = UserRole(changes["role"]).value

    for field, value in changes.items():
        setattr(target, field, value)

    await session.commit()
    await session.refresh(target)
    return target


async def request_manager(session: AsyncSession, user: User) -> User:
    """Заявка на роль менеджера из профиля (если не отмечена при регистрации)."""
    if user.role != UserRole.GUEST:
        raise ManagerRequestConflict("У вас уже есть расширенная роль")
    if user.manager_status == ManagerStatus.PENDING:
        raise ManagerRequestConflict("Заявка уже отправлена и ждёт решения администратора")
    user.manager_status = ManagerStatus.PENDING.value
    await session.commit()
    await session.refresh(user)
    return user


async def list_manager_requests(session: AsyncSession, status: ManagerStatus | None) -> list[User]:
    query = select(User).where(User.manager_status.is_not(None))
    if status is not None:
        query = query.where(User.manager_status == status.value)
    query = query.order_by(User.created_at.desc(), User.id.desc())
    return list((await session.scalars(query)).all())


async def decide_manager_request(session: AsyncSession, user_id: int, approve: bool) -> User:
    user = await get_or_404(session, user_id)
    if user.manager_status != ManagerStatus.PENDING:
        raise ManagerRequestConflict("Заявка не ожидает решения")
    if approve:
        user.manager_status = ManagerStatus.APPROVED.value
        if user.role == UserRole.GUEST:
            user.role = UserRole.MANAGER.value
    else:
        user.manager_status = ManagerStatus.REJECTED.value
    await session.commit()
    await session.refresh(user)
    return user
