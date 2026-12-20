# Система бронирования отелей

Микросервисы на FastAPI: User Service (8001), Hotel Service (8002), Booking Service (8003),
сайт на Next.js (3000) и мобильное приложение на Flutter. ТЗ — в `docs/`.

Базы данных — **SQLite**: у каждого сервиса свой файл, он создаётся сам при первом запуске
(PostgreSQL ставить не нужно).

| Участник | Папка |
|---|---|
| yahyo | `services/user-service/` |
| zainab | `services/hotel-service/` |
| umed | `services/booking-service/` |

Каждый работает в своей Git-ветке и меняет код только в папке своего сервиса.

## Docker

Каждый создаёт в своей папке Dockerfile, requirements.txt и .env.example. В Git добавляем только примеры настроек
без паролей и секретных ключей. Локальный `.env` оставляем у себя (корневой `.gitignore` его не пропустит).
Общий `docker-compose.yml` в корне проекта настраивает один участник, который объединяет сервисы. Остальные этот файл не меняют.

## Запуск всей системы одной командой

1. В корне проекта скопируйте `.env.example` в `.env`.
2. Заполните `JWT_SECRET_KEY`, `BOOKING_SERVICE_TOKEN` и `ADMIN_PASSWORD` разными значениями.
   Для секретов подойдёт результат `openssl rand -hex 32`.
3. Запустите:

```bash
docker compose up --build -d
docker compose ps            # все сервисы должны стать healthy
```

Файлы баз, миграции, демоданные отелей (`SEED_DEMO=true`) и администратор (`ADMIN_EMAIL` / `ADMIN_PASSWORD`)
создаются автоматически при старте.

| Что | Адрес |
|---|---|
| Сайт | http://localhost:3000 |
| User Service (Swagger) | http://localhost:8001/docs |
| Hotel Service (Swagger) | http://localhost:8002/docs |
| Booking Service (Swagger) | http://localhost:8003/docs |
| Письма о бронях (Mailpit) | http://localhost:8025 |

Остановить: `docker compose down`. Удалить и данные (volumes с SQLite-файлами): `docker compose down -v`.

Без Docker каждый сервис запускается из своей папки: `pip install -r requirements.txt`,
`alembic upgrade head`, `uvicorn app.main:app --port 800X` — база `data/*.db` создастся сама.

## Документация

- [Контракты API и взаимодействие сервисов](docs/api-contracts.md)
- User Service: [отчёт](docs/user-service/README.md), [интеграция](docs/user-service/INTEGRATION.md)
- Hotel Service: [отчёт](docs/hotel-service/README.md)
- Booking Service: [отчёт](docs/booking-service/README.md), [интеграция](docs/booking-service/INTEGRATION.md)
- Сайт: `frontend/web/README.md`, мобильное приложение: `frontend/mobile/README.md`
