# Booking Service: что сделано

Студент 3 (umed). Код — `services/booking-service/`, ветка `Umed`.
Сделаны Этап 1 и Этап 2 из ТЗ (раздел 5.3). Также в ветке есть клиенты: сайт `frontend/web` (Next.js)
и мобильное приложение `frontend/mobile` (Flutter).

Файлы в этой папке:
- `README.md` — этот отчёт;
- [`INTEGRATION.md`](INTEGRATION.md) — для интегратора и фронтенда: compose-блок, переменные, вызовы;
- [`openapi.json`](openapi.json) — схема API (то же, что `/openapi.json` у запущенного сервиса).

## 1. Стек

Тот же, что у User Service: FastAPI, SQLAlchemy 2 (async) + aiosqlite (база — SQLite-файл), Alembic, Pydantic v2,
pydantic-settings, PyJWT; межсервисные вызовы — `httpx.AsyncClient`; email — `aiosmtplib`;
тесты — pytest + pytest-asyncio + pytest-httpx (SQLite в памяти); ruff + black; Docker на `python:3.12-slim`.

## 2. Структура

```
services/booking-service/
├── app/
│   ├── main.py                 # приложение, CORS, ошибки, /health, фоновая сверка pending-броней
│   ├── api/routes.py           # POST/GET/DELETE /bookings, GET /bookings/{id}, POST /bookings/{id}/cancel
│   ├── api/deps.py             # текущий пользователь из JWT
│   ├── core/config.py          # настройки из env
│   ├── core/security.py        # проверка JWT от User Service
│   ├── core/errors.py          # единый формат ошибок, коды
│   ├── models/booking.py       # таблица bookings
│   ├── schemas/booking.py      # контракт 4.3
│   ├── services/bookings.py    # оркестрация: создание, отмена, компенсация, сверка
│   ├── services/clients.py     # HTTP к User / Hotel Service с повторами
│   ├── services/email.py       # email-подтверждения (SMTP)
│   └── db/migrations/versions/0001_create_bookings_table.py
├── tests/                      # 36 тестов
├── Dockerfile, .dockerignore, .env.example, requirements*.txt, pyproject.toml
```

## 3. Таблица `bookings`

| Колонка          | Тип            | Примечание                                              |
|------------------|----------------|---------------------------------------------------------|
| id               | SERIAL PK      |                                                         |
| user_id          | INTEGER        | из JWT (`sub`), индекс                                  |
| room_id          | INTEGER        | индекс                                                  |
| check_in / check_out | DATE       | `check_out > check_in` (CHECK)                          |
| nights           | INTEGER        | `> 0`                                                   |
| total_price      | NUMERIC(10,2)  | `price_per_night × nights`, Decimal, не float           |
| status           | VARCHAR(16)    | `pending` / `confirmed` / `cancelled` (CHECK)           |
| created_at       | TIMESTAMPTZ    | `now()`                                                 |
| booking_key      | VARCHAR(36)    | UNIQUE, UUID для идемпотентного `PATCH availability`    |
| hotel_id, hotel_name, room_type, price_per_night, currency | | снимок номера на момент брони |
| guest_email      | VARCHAR(255)   | куда слать письма (в API не отдаётся)                   |
| cancelled_at     | TIMESTAMPTZ    |                                                         |

Поля из ТЗ — все и с теми же типами; остальные добавлены. `alembic check` расхождений не находит.

## 4. API

Все эндпоинты требуют `Authorization: Bearer <access_token>` от User Service.

| Метод  | Путь              | Ответ | Что делает |
|--------|-------------------|-------|------------|
| POST   | `/bookings`       | 201   | создать бронь `{"room_id", "check_in", "check_out"}` |
| GET    | `/bookings`       | 200   | брони текущего пользователя (`?status=`, `limit`, `offset`) |
| GET    | `/bookings/{id}`  | 200   | детали (своя бронь; admin — любая) |
| DELETE | `/bookings/{id}`  | 200   | отмена, номер возвращается в доступные |
| POST   | `/bookings/{id}/cancel` | 200 | то же с причиной: `{"reason": "Изменились планы"}` (необязательно, до 255 символов); причина сохраняется и попадает в письмо |

В ответе брони, помимо полей контракта: `cancelled_at`, `cancel_reason`, `cancel_until`
(последний день бесплатной отмены — накануне заезда) и `can_cancel` (можно ли отменить сейчас).
Колонка `cancel_reason` добавлена миграцией `0002`.

| Метод | Путь | Код | Что делает |
|---|---|---|---|
| POST | `/bookings/{id}/reschedule` | 200 | перенос дат `{"check_in", "check_out"}` до дня заезда: сначала занимается номер на новые даты, потом освобождаются старые; цена пересчитывается; письмо «Даты брони изменены» |
| GET | `/bookings/{id}/voucher.pdf` | 200 | PDF-ваучер брони (шрифт DejaVu Sans в `app/assets/fonts`) |
| GET | `/bookings/stats` | 200 | сводка для администратора: брони по статусам, выручка по валютам, топ отелей, 30 дней, причины отмен |

Фоновая задача раз в `REMINDER_INTERVAL_SECONDS` (по умолчанию час) отправляет письмо «Завтра заезд»
по подтверждённым броням с заездом завтра — один раз на бронь. Миграция `0003`: `room_key`,
`rescheduled_at`, `reminder_sent_at`.
| GET    | `/health`         | 200   | `{"status": "ok"}` |

Ответ — строго поля контракта 4.3 плюс дополнительные (`hotel_id`, `hotel_name`, `room_type`,
`price_per_night`, `currency`), существующие поля не менялись:
```json
{"id": 55, "user_id": 1, "room_id": 10, "check_in": "2026-08-01", "check_out": "2026-08-04",
 "nights": 3, "total_price": 360.0, "status": "confirmed", "created_at": "2026-07-13T10:00:00Z",
 "hotel_id": 5, "hotel_name": "Hyatt Regency Dushanbe", "room_type": "standard",
 "price_per_night": 120.0, "currency": "USD"}
```

## 5. Как создаётся бронь

1. `user_id` берётся из токена (не из тела запроса), пользователь проверяется через `GET /users/{id}` User Service
   (токен пользователя пробрасывается).
2. Цена и остаток на даты — `GET /rooms/{id}?check_in&check_out` Hotel Service. Нет мест → 409 `ROOM_NOT_AVAILABLE`.
3. В БД пишется бронь `pending` с новым `booking_key` (UUID).
4. Номер **атомарно** занимается: `PATCH /rooms/{id}/availability` с `delta=-1`, `user_id` и сервисным токеном
   `BOOKING_SERVICE_TOKEN` (`user_id` нужен Hotel Service, чтобы разрешить гостю отзыв об отеле). Решение принимает база Hotel Service под блокировкой на запись (SQLite, `BEGIN IMMEDIATE`), поэтому
   овербукинга нет даже при параллельных запросах.
5. Статус → `confirmed`, в фоне уходит email-подтверждение.

Отказы:
- Hotel Service ответил 409 (номер успели занять) → запись удаляется, клиенту 409 `ROOM_NOT_AVAILABLE`.
- Hotel Service не ответил → неизвестно, занят ли номер: сервис отправляет `delta=+1` с тем же ключом
  (компенсация) и отвечает 503. Если и это не удалось, бронь остаётся `pending`, и фоновая задача
  раз в `RECONCILE_INTERVAL_SECONDS` возвращает номер и отменяет «зависшие» брони старше `PENDING_TIMEOUT_SECONDS`.

## 6. Этап 2

| Требование ТЗ | Как сделано |
|---|---|
| Email-подтверждение напрямую через SMTP | `aiosmtplib`, письмо HTML + текст, после ответа клиенту (BackgroundTasks), 2 попытки; письмо и при отмене. Mailtrap или любой SMTP |
| Атомарный эндпоинт Hotel Service | `PATCH /rooms/{id}/availability`, идемпотентен по `booking_key` |
| Недоступность других сервисов | повторы с экспоненциальной задержкой на обрыв, тайм-аут, 502/503/504 (`HTTP_RETRIES`, `HTTP_BACKOFF`); 503 `*_SERVICE_UNAVAILABLE` / 502 `*_SERVICE_ERROR` вместо 500 |
| Повторная отправка запроса клиентом | заголовок `Idempotency-Key` (UUID): повтор вернёт ту же бронь (200), а не создаст вторую |

## 7. Ошибки

| Код | Статус | Когда |
|-----|--------|-------|
| `VALIDATION_ERROR` | 422 | даты в прошлом, выезд не позже заезда, больше 366 ночей |
| `NOT_AUTHENTICATED` / `INVALID_TOKEN` / `TOKEN_EXPIRED` | 401 | проблемы с токеном (refresh-токен не принимается) |
| `USER_NOT_FOUND` | 404 | пользователя нет в User Service |
| `ROOM_NOT_FOUND` | 404 | номера нет в Hotel Service |
| `BOOKING_NOT_FOUND` | 404 | брони нет или она чужая |
| `ROOM_NOT_AVAILABLE` | 409 | нет свободных номеров на даты |
| `BOOKING_ALREADY_CANCELLED` | 409 | повторная отмена |
| `BOOKING_CANNOT_BE_CANCELLED` | 409 | отмена в день заезда или позже (admin может) |
| `IDEMPOTENCY_KEY_CONFLICT` | 409 | ключ уже использован для другой брони |
| `USER_SERVICE_ERROR` / `HOTEL_SERVICE_ERROR` | 502 | сервис ответил неожиданно |
| `USER_SERVICE_UNAVAILABLE` / `HOTEL_SERVICE_UNAVAILABLE` | 503 | сервис недоступен после повторов |

## 8. Тесты и проверка

`pytest` — 36 тестов (внешние вызовы мокаются через pytest-httpx): успешная бронь и контракт, Decimal-сумма,
нет пользователя / номера / мест, гонка за последний номер, недоступность User и Hotel Service, повторы,
компенсация и фоновая сверка, валидация дат, токены, идемпотентность, видимость чужих броней, отмена
(возврат номера тем же ключом, повторная, при недоступном Hotel Service, в день заезда), письма,
передача `user_id` в Hotel Service, обязательный `BOOKING_SERVICE_TOKEN`.

Вручную с настоящими User и Hotel Service (сначала на PostgreSQL 16 + Redis, после перехода всех сервисов на SQLite — повторно в Docker: из 10 одновременных броней на 4 номера прошли ровно 4):
миграция применяется и откатывается; регистрация → поиск → бронь → отмена; **10 параллельных броней
на 3 свободных номера — ровно 3 подтверждены, 7 получили `ROOM_NOT_AVAILABLE`, остаток 0**;
после отмены номер вернулся; письма пришли в Mailpit; при остановленном Hotel Service — 503 за ~1 с.
