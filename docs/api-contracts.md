# Контракты сервисов

| Сервис | Порт | Справочник |
| --- | --- | --- |
| User Service | 8001 | [Интеграция](user-service/INTEGRATION.md), [OpenAPI](user-service/openapi.json) |
| Hotel Service | 8002 | [Отчёт и примеры запросов](hotel-service/README.md), Swagger UI на `/docs` |
| Booking Service | 8003 | [Интеграция](booking-service/INTEGRATION.md), [OpenAPI](booking-service/openapi.json) |

## Вход и права

Клиент отправляет email и пароль в `POST /login` User Service и получает `access_token` и `refresh_token`. Для записи в каталог Hotel Service ожидает `Authorization: Bearer <access_token>` с ролью `admin`. Оба сервиса используют общий `JWT_SECRET_KEY` и HS256. Поиск доступен без авторизации.

## Вызовы из Booking Service

1. Проверьте пользователя через `GET /users/me` или `GET /users/{id}` User Service, передав его access-токен.
2. Получите цену, валюту и остаток через `GET /rooms/{id}?check_in=2030-06-01&check_out=2030-06-03` Hotel Service. Дата выезда исключается. Результат чтения сам по себе место не резервирует.
3. Сохраните UUID бронирования и отправьте `PATCH /rooms/{id}/availability` с заголовком `Authorization: Bearer <BOOKING_SERVICE_TOKEN>` и телом ниже.

```json
{"booking_key":"a833d584-3e47-43cd-92ff-fb17b5435100","delta":-1,"check_in":"2030-06-01","check_out":"2030-06-03"}
```

HTTP 200 подтверждает занятие одного номера на все ночи. Ответ содержит актуальный остаток. При тайм-ауте повторите запрос с тем же ключом, номером и датами. После успешного занятия повтор не спишет место второй раз. Для отмены передайте те же данные с `delta=1`. Повтор отмены также сохраняет остаток.

HTTP 409 с кодом `AVAILABILITY_CONFLICT` означает конфликт доступности или состояния брони. При первой попытке занять уже проданный номер сообщите клиенту, что подтвердить бронь не удалось. Не повторяйте конфликт с новым UUID. HTTP 404 означает, что номер отсутствует, HTTP 422 — что параметры запроса некорректны. Ошибки имеют поля `error.code`, `error.message` и `error.status`.

## Общее для всех сервисов

- Каждый сервис отвечает на `GET /health` → `{"status": "ok"}`; в Docker-образах есть `HEALTHCHECK`.
- CORS включён во всех трёх сервисах (`CORS_ORIGINS`, по умолчанию `*`).
- Неизвестный путь → HTTP 404 с кодом `NOT_FOUND` в едином формате ошибок.
- Базы данных — SQLite: у каждого сервиса свой файл (`users.db`, `hotels.db`, `bookings.db`) в своём volume.
  Чужие базы сервисы не открывают, общение только по HTTP. PostgreSQL не используется, потому что у одного
  из участников он не поддерживается; код не привязан к SQLite (вернуть PostgreSQL — `asyncpg` + `DATABASE_URL`).
