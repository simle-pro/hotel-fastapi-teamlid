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

Нужен только Docker (и Python, чтобы создать `.env`). Из корня проекта:

```bash
python make_env.py           # создаёт .env и сам генерирует ключи (один раз)
docker compose up --build -d
docker compose ps            # подождите, пока сервисы станут healthy
```

Файлы баз, миграции, демоданные отелей и администратор создаются автоматически при старте.

**Администратор:** логин `use1`, пароль `1234566` (меняется в `.env`: `ADMIN_EMAIL`, `ADMIN_PASSWORD`).

| Что | Адрес |
|---|---|
| Сайт | http://localhost:3000 |
| User Service (Swagger) | http://localhost:8001/docs |
| Hotel Service (Swagger) | http://localhost:8002/docs |
| Booking Service (Swagger) | http://localhost:8003/docs |
| Письма о бронях и заявках (Mailpit) | http://localhost:8025 |

## Роли и отзывы

| Роль | Что может |
|---|---|
| `guest` | искать и бронировать отели, оставлять отзывы (только после брони в этом отеле) |
| `manager` | всё, что гость, плюс раздел «Мои отели»: добавлять свои отели и номера, изменять и удалять их |
| `admin` | всё; видит и изменяет все отели, принимает или отклоняет заявки менеджеров, удаляет любые отзывы |

Как стать менеджером: при регистрации отметить «Я менеджер» (или нажать «Стать менеджером» в профиле).
Администратор получает уведомление в админке (вкладка «Заявки» с числом новых) и письмо в Mailpit,
затем принимает или отклоняет заявку; пользователю тоже приходит письмо. После одобрения в профиле появляется «Мои отели».

Рейтинг отеля — средняя оценка гостей (1–5). Один гость — один отзыв на отель, повторная отправка его изменяет.

## Мобильное приложение

На сайте есть страница **http://localhost:3000/download** с кнопками скачивания (APK для Android, AAB для Google Play,
IPA для iOS). Собрать APK (нужен только Docker): `./scripts/build_mobile.sh`, затем `docker compose up --build -d web`.
Телефон должен быть в той же Wi-Fi сети, что и компьютер; адрес сервера меняется в приложении: «Профиль → Сервер».
IPA собирается только на Mac с Xcode. Подробнее — `frontend/mobile/README.md`.

Остановить: `docker compose down`. Удалить и данные (volumes с SQLite-файлами): `docker compose down -v`.

Без Docker каждый сервис запускается из своей папки: `pip install -r requirements.txt`,
`alembic upgrade head`, `uvicorn app.main:app --port 800X` — база `data/*.db` создастся сама.

## Документация

- [Контракты API и взаимодействие сервисов](docs/api-contracts.md)
- User Service: [отчёт](docs/user-service/README.md), [интеграция](docs/user-service/INTEGRATION.md)
- Hotel Service: [отчёт](docs/hotel-service/README.md)
- Booking Service: [отчёт](docs/booking-service/README.md), [интеграция](docs/booking-service/INTEGRATION.md)
- Сайт: `frontend/web/README.md`, мобильное приложение: `frontend/mobile/README.md`


...
