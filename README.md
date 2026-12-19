Система бронирования отелей 
Каждый работает в своей Git-ветке и меняет код только в папке своего сервиса.Участник Папка  services/user-service/  yahyo
services/hotel-service/   zainab
services/booking-service/   umed

Docker 
Каждый создаёт в своей папке Dockerfile, requirements.txt и .env.example. В Git добавляем только примеры настроек без паролей и
секретных ключей. Локальный .env оставляем у себя.
Общий docker-compose.yml в корне проекта настраивает один участник, который объединяет сервисы. Остальные этот файл не меняют.

## Локальный запуск

В корне проекта скопируйте `.env.example` в `.env`. Заполните четыре поля разными значениями. Для каждого подойдёт результат `openssl rand -hex 32`. Пароли базы входят в URL подключения, поэтому используйте символы, допустимые в URL без экранирования.

```bash
docker compose up --build -d
docker compose exec hotel-service python -m app.seed
```

При первом запуске дождитесь окончания миграций перед загрузкой демоданных. Swagger UI доступен на `http://localhost:8001/docs` (User Service) и `http://localhost:8002/docs` (Hotel Service). Описание взаимодействия с Booking Service приведено в [контрактах API](docs/api-contracts.md).
