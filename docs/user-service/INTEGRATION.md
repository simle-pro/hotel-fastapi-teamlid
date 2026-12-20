# User Service: как интегрироваться (для Hotel / Booking Service и фронтенда)

> Этот файл написан для других участников команды и их AI-ассистентов.
> Здесь всё, что нужно, чтобы вызывать User Service, проверять его JWT и собрать
> общий `docker-compose.yml` без конфликтов. Отчёт о самом сервисе: [README.md](README.md).
> Машиночитаемая схема API: [openapi.json](openapi.json).
> Контракты всей системы: [docs/api-contracts.md](../api-contracts.md).
> Базы данных во всех сервисах — SQLite (у каждого сервиса свой файл).

## 0. Коротко

| Что                      | Значение                                                        |
|--------------------------|-----------------------------------------------------------------|
| Код                      | `services/user-service/` (ветка `feature/user-service`)         |
| Порт                     | `8001`                                                          |
| Адрес из других контейнеров | `http://user-service:8001`                                  |
| Адрес с хоста и из браузера | `http://localhost:8001`                                     |
| Swagger                  | `http://localhost:8001/docs`                                    |
| Health                   | `GET /health` → `{"status": "ok"}`                              |
| База                     | свой SQLite-файл `/app/data/users.db` (volume `user-data`)     |
| JWT                      | HS256, секрет `JWT_SECRET_KEY` (**общий для всех сервисов**)    |
| Формат ошибок            | `{"error": {"code", "message", "status"}}`                      |
| Python / стек            | 3.12, FastAPI, SQLAlchemy 2 async, aiosqlite, Alembic, PyJWT    |

## 1. Карта файлов User Service

| Что ищете                         | Файл                                                        |
|-----------------------------------|-------------------------------------------------------------|
| Все эндпоинты                     | `services/user-service/app/api/routes.py`                   |
| Проверка токена (зависимость)     | `services/user-service/app/api/deps.py`                     |
| Создание и проверка JWT           | `services/user-service/app/core/security.py`                |
| Единый формат ошибок, коды        | `services/user-service/app/core/errors.py`                  |
| Настройки (env-переменные)        | `services/user-service/app/core/config.py`, `.env.example`  |
| Схемы запросов и ответов          | `services/user-service/app/schemas/`                        |
| Модель таблицы `users`            | `services/user-service/app/models/user.py`                  |
| Миграции                          | `services/user-service/app/db/migrations/versions/`         |
| Ожидание БД при старте            | `services/user-service/app/scripts/wait_for_db.py`          |
| Создание админа                   | `services/user-service/app/scripts/create_admin.py`         |
| Dockerfile                        | `services/user-service/Dockerfile`                          |
| Тесты                             | `services/user-service/tests/`                              |

`app/core/errors.py` и `app/core/security.py` (функция `decode_token`) можно скопировать
в свой сервис как основу: единый формат ошибок и проверка JWT там уже готовы.
**Копируйте их к себе, а не импортируйте из чужой папки**: сервисы не должны зависеть друг от друга по коду.

## 2. Эндпоинты

| Метод | Путь          | Токен  | Тело запроса                                  | Ответ                    |
|-------|---------------|--------|-----------------------------------------------|--------------------------|
| POST  | `/register`   | —      | `email, password, first_name?, last_name?, phone?, as_manager?` | 201 `UserProfile` |
| POST  | `/login`      | —      | `email, password`                             | 200 `TokenPair`          |
| POST  | `/refresh`    | —      | `refresh_token`                               | 200 `TokenPair`          |
| GET   | `/users/me`   | Bearer | —                                             | 200 `UserProfile`        |
| GET   | `/users/{id}` | Bearer | —                                             | 200 `User` / 404         |
| PUT   | `/users/{id}` | Bearer | `first_name?, last_name?, phone?, role?`      | 200 `UserProfile` / 403 / 404 |
| POST  | `/users/me/manager-request` | Bearer | —                       | 200 `UserProfile` / 409  |
| GET   | `/manager-requests?status=` | Bearer admin | `pending` (по умолч.), `approved`, `rejected`, `all` | 200 `[UserProfile]` |
| POST  | `/manager-requests/{id}/approve` | Bearer admin | —            | 200 `UserProfile` / 404 / 409 |
| POST  | `/manager-requests/{id}/reject`  | Bearer admin | —            | 200 `UserProfile` / 404 / 409 |
| GET   | `/health`     | —      | —                                             | 200                      |

`User` (контракт 4.1, ровно эти поля):
```json
{"id": 1, "email": "user@example.com", "first_name": "Aziz",
 "last_name": "Davlatov", "phone": "+992900000000", "role": "guest"}
```
`first_name`, `last_name` и `phone` могут быть `null`. `role` принимает значения `guest`, `manager` или `admin`.
`GET /users/{id}` (его вызывает Booking Service) возвращает ровно эти поля.

`UserProfile` = `User` + `manager_status`: `null` (заявки не было), `pending`, `approved` или `rejected`.

Заявка менеджера: `as_manager: true` при регистрации или `POST /users/me/manager-request` → `manager_status = pending`,
администратору уходит письмо (`ADMIN_NOTIFY_EMAIL`, SMTP — в compose это Mailpit). `approve` делает `role = manager`,
`reject` оставляет `guest`; пользователь получает письмо о решении. Повторная заявка при `pending` или уже менеджеру → 409
`MANAGER_REQUEST_CONFLICT`. Роль в старом access-токене не меняется — клиент вызывает `POST /refresh`, новый токен
берёт роль из базы.

`TokenPair`:
```json
{"access_token": "eyJ...", "refresh_token": "eyJ...", "token_type": "bearer"}
```

Логин принимает **JSON**, а не form-data. В поле `email` можно передать и логин администратора (`use1`):
```bash
curl -X POST http://localhost:8001/login -H 'Content-Type: application/json' \
     -d '{"email":"user@example.com","password":"Secret123!"}'
```

## 3. Проверка JWT в своём сервисе (Hotel / Booking)

Payload access-токена:
```json
{"sub": "1", "email": "user@example.com", "role": "guest",
 "type": "access", "iat": 1766000000, "exp": 1766001800}
```

- `sub` — это id пользователя **строкой**, переводите его через `int(payload["sub"])`.
- Принимайте только `type == "access"`. Refresh-токен тоже подписан тем же секретом,
  без этой проверки им можно было бы ходить вместо access.
- Срок жизни: access 30 минут, refresh 7 дней.

Готовая зависимость для FastAPI (PyJWT):
```python
# app/core/security.py вашего сервиса
from typing import Annotated
import jwt
from fastapi import Depends
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from app.core.config import settings          # JWT_SECRET_KEY, JWT_ALGORITHM
from app.core.errors import AppError          # см. раздел 5

bearer = HTTPBearer(auto_error=False)

async def get_token_payload(
    creds: Annotated[HTTPAuthorizationCredentials | None, Depends(bearer)],
) -> dict:
    if creds is None:
        raise AppError("NOT_AUTHENTICATED", "Требуется авторизация", 401)
    try:
        payload = jwt.decode(creds.credentials, settings.jwt_secret_key,
                             algorithms=[settings.jwt_algorithm])
    except jwt.ExpiredSignatureError:
        raise AppError("TOKEN_EXPIRED", "Срок действия токена истёк", 401)
    except jwt.PyJWTError:
        raise AppError("INVALID_TOKEN", "Недействительный токен", 401)
    if payload.get("type") != "access":
        raise AppError("INVALID_TOKEN", "Ожидался access-токен", 401)
    return payload  # payload["sub"], payload["role"], payload["email"]

# только для админа (например, POST /hotels):
async def require_admin(payload: Annotated[dict, Depends(get_token_payload)]) -> dict:
    if payload.get("role") != "admin":
        raise AppError("FORBIDDEN", "Требуются права администратора", 403)
    return payload
```
Чтобы проверять токен, обращаться к User Service не нужно: хватает общего секрета.

## 4. Booking Service: как вызывать User Service

`GET /users/{id}` требует Bearer-токен. Booking Service **пробрасывает токен пользователя**,
с которым пришёл запрос:

```python
import httpx

async def fetch_user(user_id: int, token: str) -> dict:
    try:
        async with httpx.AsyncClient(base_url=settings.user_service_url, timeout=5.0) as client:
            resp = await client.get(f"/users/{user_id}",
                                    headers={"Authorization": f"Bearer {token}"})
    except httpx.RequestError:
        raise AppError("USER_SERVICE_UNAVAILABLE", "User Service недоступен", 503)
    if resp.status_code == 404:
        raise AppError("USER_NOT_FOUND", "Пользователь не найден", 404)
    if resp.status_code == 401:
        raise AppError("INVALID_TOKEN", "Недействительный токен", 401)
    if resp.status_code != 200:
        raise AppError("USER_SERVICE_ERROR", "Ошибка User Service", 502)
    return resp.json()
```

- `user_id` для брони берите из токена (`int(payload["sub"])`), а не из тела запроса.
- `USER_SERVICE_URL=http://user-service:8001` внутри compose и `http://localhost:8001` при локальном запуске.
- Коды ответов User Service: 200, 401 (`NOT_AUTHENTICATED` / `INVALID_TOKEN` / `TOKEN_EXPIRED`), 404 (`USER_NOT_FOUND`).

Мок для тестов (pytest-httpx):
```python
def test_booking_ok(httpx_mock):
    httpx_mock.add_response(
        url="http://user-service:8001/users/1",
        json={"id": 1, "email": "user@example.com", "first_name": "Aziz",
              "last_name": "Davlatov", "phone": "+992900000000", "role": "guest"},
    )
    httpx_mock.add_response(
        url="http://user-service:8001/users/999", status_code=404,
        json={"error": {"code": "USER_NOT_FOUND",
                        "message": "Пользователь с указанным ID не найден", "status": 404}},
    )
```

Для тестов нужен токен, подписанный тем же секретом:
```python
import jwt, time
token = jwt.encode({"sub": "1", "email": "user@example.com", "role": "guest",
                    "type": "access", "exp": int(time.time()) + 600},
                   "<JWT_SECRET_KEY из тестовых env>", algorithm="HS256")
```

## 5. Единый формат ошибок

```json
{"error": {"code": "USER_NOT_FOUND", "message": "Пользователь с указанным ID не найден", "status": 404}}
```
Готовая реализация есть в `services/user-service/app/core/errors.py`: класс `AppError(code, message, status_code)`
и функция `register_error_handlers(app)`. Она переводит в этот формат и `HTTPException`,
и ошибки валидации (422), и 404 на неизвестный путь, и 500.
Коды User Service: `VALIDATION_ERROR`, `EMAIL_ALREADY_EXISTS`, `INVALID_CREDENTIALS`,
`NOT_AUTHENTICATED`, `INVALID_TOKEN`, `TOKEN_EXPIRED`, `FORBIDDEN`, `USER_NOT_FOUND`, `NOT_FOUND`, `INTERNAL_ERROR`.
Пишите коды в `UPPER_SNAKE_CASE` с префиксом своей сущности (`ROOM_NOT_FOUND`, `BOOKING_NOT_FOUND`).

## 6. Фронтенд

- Сервисы вызываются напрямую, gateway нет. Для этого в User Service включён CORS
  (`CORS_ORIGINS=*` по умолчанию). **Hotel и Booking Service тоже должны включить `CORSMiddleware`**,
  иначе браузер заблокирует запросы.
- Токены хранятся на фронте, и при каждом запросе к любому сервису уходит заголовок `Authorization: Bearer <access_token>`.
- Если любой сервис ответил 401 `TOKEN_EXPIRED`, нужно вызвать `POST /refresh` и повторить запрос.

## 7. Docker и docker-compose: правила, чтобы не было конфликтов

Общий `docker-compose.yml` в корне уже собран: в нём все три сервиса, их базы, Redis, Mailpit и сайт.
Вся система поднимается одной командой (см. корневой `README.md`). Его правит **только один участник, интегратор**,
остальные меняют только свою папку `services/<сервис>/`.

### Соглашения (все придерживаются одних)

| Что                        | user                  | hotel                  | booking                   |
|----------------------------|-----------------------|------------------------|---------------------------|
| Имя сервиса в compose      | `user-service`        | `hotel-service`        | `booking-service`         |
| Порт (внутри = снаружи)    | `8001`                | `8002`                 | `8003`                    |
| Файл SQLite в контейнере   | `/app/data/users.db`  | `/service/data/hotels.db` | `/app/data/bookings.db` |
| Volume для данных БД       | `user-data`           | `hotel-data`           | `booking-data`            |

### Что важно

1. **`JWT_SECRET_KEY` один на всех.** Пусть он задаётся в корневом `.env` и передаётся
   во все три сервиса через `${JWT_SECRET_KEY}`. Если секреты разные, токен от User Service отвергнут Hotel и Booking.
   Длина секрета — не меньше 32 символов.
2. **Внутри compose обращайтесь по имени сервиса**: `http://user-service:8001`. `localhost` внутри контейнера
   указывает на сам контейнер.
3. **Базы — SQLite-файлы**, отдельных контейнеров БД нет. Каждый сервис пишет только в свой файл в своём volume;
   чужие файлы не открывать — общение только по HTTP (database-per-service).
4. **Не задавайте `container_name`.** Иначе при запуске двух копий проекта или на другом компьютере имена совпадут.
5. **Не пишите `version:` в compose.** Новый Docker его игнорирует и выводит предупреждение.
6. **Порядок старта.** Каждый сервис при старте проверяет, что база открывается (`wait_for_db`), выполняет
   `alembic upgrade head` и запускает uvicorn. Папка для SQLite-файла создаётся сама.
7. **Healthcheck.** У образов всех трёх сервисов есть `HEALTHCHECK` на `/health`. Booking Service и сайт
   ждут `user-service` и `hotel-service` с `condition: service_healthy`.
8. **В каждом сервисе свои `.gitignore` и `.dockerignore`.** Не кладите в git `.env`, `__pycache__`, `.venv`.
   Корневой `.gitignore` уже игнорирует `.env` и кэши Python во всём проекте; его тоже правит только интегратор.
9. **Python 3.12** в Dockerfile у всех (`FROM python:3.12-slim`), каждый сервис слушает `0.0.0.0:<свой порт>`.
10. **Версии библиотек** лучше держать одинаковыми (см. `services/user-service/requirements.txt`):
    FastAPI 0.168, SQLAlchemy 2.1, aiosqlite 0.22, Alembic 1.20, Pydantic 2.14, PyJWT 2.15.
11. **Alembic.** У каждого сервиса своя БД, поэтому общей таблицы `alembic_version` нет и конфликтов миграций
    между сервисами не будет. Ревизии внутри своего сервиса нумеруйте по порядку (`0001`, `0002`, …).

### Блок User Service в корневом docker-compose.yml (как он есть)

```yaml
  user-service:
    build: ./services/user-service
    ports:
      - "8001:8001"
    environment:
      DATABASE_URL: sqlite+aiosqlite:////app/data/users.db
      JWT_SECRET_KEY: ${JWT_SECRET_KEY:?Set JWT_SECRET_KEY}
      CORS_ORIGINS: ${CORS_ORIGINS:-*}
      ADMIN_EMAIL: ${ADMIN_EMAIL:-}
      ADMIN_PASSWORD: ${ADMIN_PASSWORD:-}
    volumes:
      - user-data:/app/data
```

Все значения берутся из корневого `.env` (образец — корневой `.env.example`, в git только он).
Если заданы `ADMIN_EMAIL` и `ADMIN_PASSWORD`, при старте создаётся администратор.
Booking Service и сайт ждут `user-service: condition: service_healthy`.

## 8. Git

- Каждый работает в своей ветке и меняет только свою папку `services/<сервис>/`,
  а документацию кладёт в `docs/<сервис>/`. Тогда при слиянии не будет конфликтов.
- Общие контракты и порядок вызовов из Booking Service описаны в [docs/api-contracts.md](../api-contracts.md).
  Его меняют только по согласию всей команды. User Service соблюдает контракт 4.1 и формат JWT 4.4,
  сверх контракта добавлено только поле `type` в JWT. Booking Service может проверять пользователя
  и через `GET /users/me`, и через `GET /users/{id}` — оба требуют access-токен.

## 9. Если что-то не работает

| Симптом                                       | Причина                                                 |
|-----------------------------------------------|---------------------------------------------------------|
| Hotel или Booking отвечают 401 на токен от User | разные `JWT_SECRET_KEY` или не тот `JWT_ALGORITHM`    |
| `Connection refused` к `localhost:8001` из контейнера | используйте `http://user-service:8001`          |
| Браузер: `CORS policy`                        | в вызываемом сервисе не включён `CORSMiddleware`        |
| `GET /users/{id}` → 401                       | не передан заголовок `Authorization: Bearer ...`        |
| 401 `INVALID_TOKEN` «Ожидался access-токен»   | вместо access передан refresh-токен                     |
| Контейнер user-service перезапускается        | БД недоступна дольше `DB_WAIT_TIMEOUT` или неверный `DATABASE_URL` |
| `/login` → 422                                | тело отправлено как form-data, а нужен JSON             |
