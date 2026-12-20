# User Service: что сделано

Студент 1. Код лежит в `services/user-service/`, ветка `feature/user-service`.
Сделаны Этап 1 и Этап 2 из ТЗ (раздел 5.1), только бэкенд на FastAPI.

Файлы в этой папке:
- `README.md` — этот отчёт: что сделано и как устроено;
- [`INTEGRATION.md`](INTEGRATION.md) — для других студентов и их AI: где что лежит, как вызывать API,
  как проверять JWT, правила Docker и compose без конфликтов;
- [`openapi.json`](openapi.json) — схема API (то же, что `/openapi.json` у запущенного сервиса).

## 1. Стек

| Что               | Чем                                              |
|-------------------|--------------------------------------------------|
| Фреймворк         | FastAPI                                          |
| БД / ORM          | SQLite (файл), SQLAlchemy 2 (async) + aiosqlite   |
| Миграции          | Alembic (async `env.py`)                         |
| Валидация         | Pydantic v2 (`EmailStr`, длина полей, телефон)   |
| Настройки         | pydantic-settings + `.env`                       |
| Пароли            | `bcrypt`                                         |
| JWT               | PyJWT, HS256, общий секрет `JWT_SECRET_KEY`      |
| Тесты             | pytest + pytest-asyncio + httpx (SQLite в памяти)|
| Линтеры           | ruff + black                                     |
| Контейнер         | Dockerfile на `python:3.12-slim`                 |

## 2. Структура

```
services/user-service/
├── app/
│   ├── main.py                 # приложение, CORS, обработчики ошибок, /health
│   ├── api/
│   │   ├── routes.py           # все эндпоинты
│   │   └── deps.py             # текущий пользователь из JWT, require_admin
│   ├── core/
│   │   ├── config.py           # настройки из env
│   │   ├── security.py         # bcrypt, создание и проверка JWT
│   │   └── errors.py           # единый формат ошибок
│   ├── models/user.py          # таблица users, роли guest/admin
│   ├── schemas/                # Pydantic-схемы (контракт)
│   ├── services/users.py       # бизнес-логика
│   ├── scripts/
│   │   ├── create_admin.py     # создание администратора
│   │   └── wait_for_db.py      # ожидание БД при старте контейнера
│   └── db/
│       ├── session.py
│       └── migrations/versions/0001_create_users_table.py
├── tests/                      # 26 тестов
├── alembic.ini
├── Dockerfile, .dockerignore
├── requirements.txt, requirements-dev.txt
├── pyproject.toml              # настройки pytest / ruff / black
├── .env.example
└── README.md
```

## 3. Таблица `users`

| Колонка          | Тип          | Ограничения                  |
|------------------|--------------|------------------------------|
| id               | SERIAL       | PRIMARY KEY                  |
| email            | VARCHAR(255) | UNIQUE, NOT NULL, индекс     |
| hashed_password  | VARCHAR(255) | NOT NULL                     |
| first_name       | VARCHAR(100) |                              |
| last_name        | VARCHAR(100) |                              |
| phone            | VARCHAR(32)  |                              |
| role             | VARCHAR(20)  | NOT NULL, DEFAULT 'guest' (`guest` / `manager` / `admin`) |
| manager_status   | VARCHAR(20)  | NULL / `pending` / `approved` / `rejected` (миграция 0002) |
| created_at       | TIMESTAMP    | NOT NULL, DEFAULT now()      |

Email перед сохранением приводится к нижнему регистру, поэтому `User@x.com` и `user@x.com`
считаются одним адресом.

## 4. API

### POST /register → 201
```json
{"email": "user@example.com", "password": "Secret123!",
 "first_name": "Aziz", "last_name": "Davlatov", "phone": "+992900000000"}
```
Пароль: 8–72 символа (bcrypt учитывает только первые 72 байта). Телефон: `+` и 7–15 цифр.
Ответ — пользователь в формате контракта 4.1. Тот же email ещё раз → **409 `EMAIL_ALREADY_EXISTS`**.

### POST /login → 200
```json
{"email": "user@example.com", "password": "Secret123!"}
```
```json
{"access_token": "...", "refresh_token": "...", "token_type": "bearer"}
```
Поле `email` при входе принимает и email, и логин администратора (например, `use1`):
администратор создаётся при старте и может иметь короткий логин. Регистрация по-прежнему
требует настоящий email и пароль от 8 символов.
Неверный email или пароль → **401 `INVALID_CREDENTIALS`**. Ошибка одна и та же, а для
несуществующего email тоже выполняется проверка bcrypt, так что ни по ответу, ни по времени
ответа нельзя узнать, зарегистрирован ли email.

### POST /refresh → 200 (Этап 2)
```json
{"refresh_token": "..."}
```
Возвращает новую пару токенов. Роль и email берутся из БД, поэтому если админ поменял роль,
новый токен её уже содержит. Если передать access-токен вместо refresh → 401 `INVALID_TOKEN`.

### GET /users/me → 200
Нужен заголовок `Authorization: Bearer <access_token>`.

### GET /users/{id} → 200
Для Booking Service. Нужен Bearer-токен: Booking Service просто передаёт дальше токен
пользователя, который пришёл к нему. Ответ строго по контракту 4.1:
```json
{"id": 1, "email": "user@example.com", "first_name": "Aziz",
 "last_name": "Davlatov", "phone": "+992900000000", "role": "guest"}
```
Нет пользователя → **404 `USER_NOT_FOUND`**.

### PUT /users/{id} → 200
Можно передать любые из полей `first_name`, `last_name`, `phone`, `role`; меняются только переданные.
- свой профиль может менять любой пользователь;
- чужой профиль может менять только `admin`, иначе 403 `FORBIDDEN`;
- поле `role` может менять только `admin`, иначе 403 `FORBIDDEN`.

## 5. JWT (контракт 4.4)

```json
{"sub": "1", "email": "user@example.com", "role": "guest",
 "type": "access", "iat": 1766000000, "exp": 1766001800}
```

- Алгоритм `HS256`, секрет `JWT_SECRET_KEY`. **Он должен быть одинаковым у всех трёх сервисов**,
  иначе Hotel и Booking Service не смогут проверить токен.
- access-токен живёт `ACCESS_TOKEN_EXPIRE_MINUTES` (30 мин), refresh — `REFRESH_TOKEN_EXPIRE_DAYS` (7 дней).
- Поле `type` (`access` / `refresh`) добавлено сверх контракта. Остальные поля контракта не менялись.
  Другим сервисам стоит принимать только `type == "access"`.

Как проверить токен в Hotel / Booking Service:
```python
import jwt
payload = jwt.decode(token, JWT_SECRET_KEY, algorithms=["HS256"])
if payload.get("type") != "access":
    ...  # 401
user_id = int(payload["sub"])
role = payload["role"]
```

## 6. Ошибки (раздел 3.6)

Все ошибки, включая ошибки валидации, 404 на неизвестный путь и 500, приходят в одном формате:
```json
{"error": {"code": "USER_NOT_FOUND", "message": "Пользователь с указанным ID не найден", "status": 404}}
```

| Код                    | Статус | Когда                                         |
|------------------------|--------|-----------------------------------------------|
| `VALIDATION_ERROR`     | 422    | неверные данные запроса                       |
| `EMAIL_ALREADY_EXISTS` | 409    | повторная регистрация                         |
| `INVALID_CREDENTIALS`  | 401    | неверный логин или пароль                     |
| `NOT_AUTHENTICATED`    | 401    | нет заголовка Authorization                   |
| `INVALID_TOKEN`        | 401    | подпись неверна, не тот тип токена, пользователя нет |
| `TOKEN_EXPIRED`        | 401    | срок токена истёк                             |
| `FORBIDDEN`            | 403    | нет прав                                      |
| `USER_NOT_FOUND`       | 404    | пользователь не найден                        |
| `NOT_FOUND`            | 404    | неизвестный путь                              |
| `INTERNAL_ERROR`       | 500    | непредвиденная ошибка                         |

## 7. Роли (Этап 2)

- `guest` — по умолчанию при регистрации.
- `manager` — продавец отелей. Пользователь подаёт заявку (галочка «Я менеджер» при регистрации → `as_manager: true`,
  или `POST /users/me/manager-request`), администратор получает письмо и видит заявку в `GET /manager-requests`,
  затем `POST /manager-requests/{id}/approve` (роль `manager`) или `/reject`. Пользователю приходит письмо о решении.
  Письма отправляет `app/services/notifications.py` (aiosmtplib) в фоне; без `SMTP_HOST` они только пишутся в лог.
- `admin` — назначается скриптом `python -m app.scripts.create_admin <логин> <пароль>`,
  автоматически при старте контейнера (если заданы `ADMIN_EMAIL` и `ADMIN_PASSWORD`; в проекте — `use1` / `1234566`)
  или другим админом через `PUT /users/{id}` с `{"role": "admin"}`.
- В коде есть зависимость `require_admin` (`app/api/deps.py`) для эндпоинтов только для админа.

## 8. Переменные окружения (`.env.example`)

| Переменная                    | Пример                                                   |
|-------------------------------|----------------------------------------------------------|
| `DATABASE_URL`                | `sqlite+aiosqlite:///./data/users.db` (файл создаётся сам) |
| `JWT_SECRET_KEY`              | общий для всех сервисов, не меньше 32 символов           |
| `JWT_ALGORITHM`               | `HS256`                                                  |
| `ACCESS_TOKEN_EXPIRE_MINUTES` | `30`                                                     |
| `REFRESH_TOKEN_EXPIRE_DAYS`   | `7`                                                      |
| `CORS_ORIGINS`                | `*` или адреса фронтенда через запятую                    |
| `DB_WAIT_TIMEOUT`             | `60` — сколько секунд ждать БД при старте                |
| `ADMIN_EMAIL`, `ADMIN_PASSWORD` | необязательно: администратор, создаваемый при старте   |
| `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASSWORD`, `SMTP_STARTTLS` | почта для писем о заявках (в compose — Mailpit) |
| `ADMIN_NOTIFY_EMAIL` | куда приходят письма о новых заявках |

## 9. Docker

- Образ на `python:3.12-slim`, работает от непривилегированного пользователя `appuser`.
- База — SQLite-файл `/app/data/users.db`; в compose папка `/app/data` вынесена в volume `user-data`, данные переживают пересборку.
- При старте: `wait_for_db` (проверяет, что база открывается, до `DB_WAIT_TIMEOUT` секунд), потом `alembic upgrade head`, потом (если заданы `ADMIN_EMAIL` и `ADMIN_PASSWORD`) создание администратора, потом uvicorn на `0.0.0.0:8001`.
- `HEALTHCHECK` на `GET /health`, поэтому в compose можно писать `condition: service_healthy`.
- Сервис уже подключён в корневой `docker-compose.yml`; правила без конфликтов: [INTEGRATION.md, раздел 7](INTEGRATION.md#7-docker-и-docker-compose-правила-чтобы-не-было-конфликтов).

## 10. CORS

Фронтенд обращается к сервисам напрямую из браузера, поэтому включён `CORSMiddleware`.
Разрешённые адреса задаются в `CORS_ORIGINS`, по умолчанию `*`.

## 11. Тесты

`pytest` — 37 тестов, все проходят. Проверяется:
- регистрация, формат ответа по контракту, пароль не возвращается и хранится как bcrypt-хеш;
- повторный email (и в другом регистре) → 409 в едином формате;
- логин, содержимое JWT, неверный пароль, несуществующий email;
- refresh, подмена access↔refresh, просроченный токен, токен с чужим секретом;
- `/users/me`, `/users/{id}`, 404, права на `PUT` (свой / чужой / роль / admin);
- единый формат ошибок для 422 и неизвестного пути, заголовок `WWW-Authenticate` у 401;
- CORS preflight и `/health`;
- заявки менеджеров (`tests/test_managers.py`): регистрация с `as_manager`, заявка из профиля, 409 на повтор,
  список для админа, 403 для остальных, одобрение и отклонение, письма администратору и пользователю.

Также вручную проверено на SQLite-файле: миграция применяется, `alembic check` не находит
расхождений модели и миграции, все эндпоинты отвечают правильно (вся система — в Docker).

## 12. Отличия от ТЗ

- **SQLite вместо PostgreSQL.** У одного из участников PostgreSQL не поддерживается, поэтому все три сервиса
  по решению команды используют SQLite: у каждого свой файл базы (database-per-service сохраняется).
  Подключение настроено в `app/db/session.py`: внешние ключи, WAL и `BEGIN IMMEDIATE` (параллельные
  записи ждут очереди до 30 с, а не падают). Код не привязан к SQLite: чтобы вернуть PostgreSQL,
  достаточно установить `asyncpg` и указать `postgresql+asyncpg://...` в `DATABASE_URL`.

- Пароли хешируются библиотекой `bcrypt` напрямую, без `passlib`: passlib больше не поддерживается
  и ломается с новыми версиями bcrypt. Алгоритм тот же — bcrypt.
- В JWT добавлено поле `type`, чтобы refresh-токен нельзя было использовать как access.
- `GET /users/{id}` требует Bearer-токен (любого авторизованного пользователя).
