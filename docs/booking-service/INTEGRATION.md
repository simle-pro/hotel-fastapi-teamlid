# Booking Service: интеграция

> Для интегратора `docker-compose.yml` и для фронтенда. Отчёт о сервисе: [README.md](README.md).

## 0. Коротко

| Что | Значение |
|-----|----------|
| Порт | `8003` |
| Адрес из контейнеров | `http://booking-service:8003` |
| Swagger | `http://localhost:8003/docs` |
| Health | `GET /health` (есть `HEALTHCHECK` в образе) |
| База | свой SQLite-файл `/app/data/bookings.db` (volume `booking-data`) |
| Зависит от | `user-service` (проверка пользователя), `hotel-service` (цена, остаток, атомарное занятие) |

## 1. Переменные окружения

| Переменная | Обязательна | Пример / по умолчанию |
|---|---|---|
| `DATABASE_URL` | нет | `sqlite+aiosqlite:///./data/bookings.db` (в compose `sqlite+aiosqlite:////app/data/bookings.db`) |
| `JWT_SECRET_KEY` | да | **тот же**, что у User и Hotel Service |
| `USER_SERVICE_URL` | да | `http://user-service:8001` |
| `HOTEL_SERVICE_URL` | да | `http://hotel-service:8002` |
| `BOOKING_SERVICE_TOKEN` | да | **тот же**, что `BOOKING_SERVICE_TOKEN` у Hotel Service |
| `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASSWORD`, `SMTP_STARTTLS` | нет | пусто — письма не отправляются |
| `SMTP_FROM` | нет | `Hotel Booking <no-reply@hotel-booking.local>` |
| `HTTP_TIMEOUT`, `HTTP_RETRIES`, `HTTP_BACKOFF` | нет | `5`, `3`, `0.3` |
| `PENDING_TIMEOUT_SECONDS`, `RECONCILE_INTERVAL_SECONDS` | нет | `120`, `30` |
| `CORS_ORIGINS` | нет | `*` |

## 2. Блок для корневого docker-compose.yml

Этот блок уже добавлен в корневой `docker-compose.yml` (там же зависимости ждут `service_healthy`
у User и Hotel Service). Ниже — для справки:

```yaml
  # Локальная «почта» для писем (веб-интерфейс http://localhost:8025). Вместо неё можно Mailtrap.
  mailpit:
    image: axllent/mailpit
    ports:
      - "8025:8025"

  booking-service:
    build: ./services/booking-service
    ports:
      - "8003:8003"
    environment:
      DATABASE_URL: sqlite+aiosqlite:////app/data/bookings.db
      JWT_SECRET_KEY: ${JWT_SECRET_KEY:?Set JWT_SECRET_KEY}
      BOOKING_SERVICE_TOKEN: ${BOOKING_SERVICE_TOKEN:?Set BOOKING_SERVICE_TOKEN}
      USER_SERVICE_URL: http://user-service:8001
      HOTEL_SERVICE_URL: http://hotel-service:8002
      SMTP_HOST: ${SMTP_HOST:-mailpit}
      SMTP_PORT: ${SMTP_PORT:-1025}
    volumes:
      - booking-data:/app/data
    depends_on:
      user-service:
        condition: service_healthy
      hotel-service:
        condition: service_healthy
```

## 3. Фронтенд

- Сервис включает `CORSMiddleware` (`CORS_ORIGINS`), браузер может звать его напрямую.
- `POST /bookings` лучше отправлять с заголовком `Idempotency-Key: <uuid>` — двойное нажатие не создаст две брони.
- На `401 TOKEN_EXPIRED` — `POST /refresh` в User Service и повтор.
- Статус `pending` показывать как «обрабатывается»: такая бронь либо подтвердится, либо будет снята автоматически.

## 4. Локальный запуск без Docker

```bash
cd services/booking-service
python3.12 -m venv .venv && source .venv/bin/activate
pip install -r requirements-dev.txt
cp .env.example .env          # DATABASE_URL, JWT_SECRET_KEY, URL сервисов, BOOKING_SERVICE_TOKEN
alembic upgrade head
uvicorn app.main:app --port 8003
pytest                        # 33 теста, внешние сервисы и БД не нужны
```
