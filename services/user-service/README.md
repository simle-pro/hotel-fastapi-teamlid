# User Service

Сервис пользователей системы бронирования отелей: регистрация, аутентификация,
выдача JWT (access + refresh), профили и роли (`guest` / `admin`).

- Порт: **8001**
- Swagger: http://localhost:8001/docs
- OpenAPI: http://localhost:8001/openapi.json

## Эндпоинты

| Метод | Путь          | Авторизация | Назначение                                        |
|-------|---------------|-------------|---------------------------------------------------|
| POST  | `/register`   | нет         | Регистрация (201), повторный email → 409          |
| POST  | `/login`      | нет         | Выдача `access_token` + `refresh_token`           |
| POST  | `/refresh`    | нет         | Новая пара токенов по `refresh_token`             |
| GET   | `/users/me`   | Bearer      | Профиль текущего пользователя                     |
| GET   | `/users/{id}` | Bearer      | Пользователь по id (для других сервисов)          |
| PUT   | `/users/{id}` | Bearer      | Обновить профиль (свой; чужой и роль — только admin) |
| GET   | `/health`     | нет         | Проверка, что сервис жив                          |

## Запуск локально

```bash
cd services/user-service
python -m venv .venv && source .venv/bin/activate
pip install -r requirements-dev.txt
cp .env.example .env          # указать JWT_SECRET_KEY (база — SQLite-файл data/users.db, создаётся сама)
alembic upgrade head
uvicorn app.main:app --reload --port 8001
```

## Запуск в Docker

```bash
docker build -t user-service .
docker run -p 8001:8001 -v user-data:/app/data \
  -e JWT_SECRET_KEY=<общий-секрет> \
  user-service
```

При старте контейнер ждёт БД (до `DB_WAIT_TIMEOUT` секунд), применяет миграции
(`alembic upgrade head`) и запускает uvicorn. Есть `HEALTHCHECK` на `/health`.

Как интегрироваться другим сервисам и собрать общий compose: `docs/user-service/INTEGRATION.md`.

## Администратор

Логин может быть не email, пароль — любой. Если пользователь уже есть, он становится admin и получает новый пароль.

```bash
python -m app.scripts.create_admin use1 1234566
```

## Тесты и линтеры

```bash
pytest
ruff check . && black --check .
```

Тесты работают на SQLite в памяти, ничего поднимать не нужно.
