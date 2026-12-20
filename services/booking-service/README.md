# Booking Service

Сервис студента 3: создание, просмотр и отмена бронирований. Проверяет пользователя в User Service,
атомарно занимает номер в Hotel Service, отправляет email-подтверждения. Порт — 8003.

- Отчёт и описание API: [docs/booking-service/README.md](../../docs/booking-service/README.md)
- Интеграция, переменные, блок для docker-compose: [docs/booking-service/INTEGRATION.md](../../docs/booking-service/INTEGRATION.md)
- Swagger: `http://localhost:8003/docs`

```bash
pip install -r requirements-dev.txt
cp .env.example .env
alembic upgrade head
uvicorn app.main:app --port 8003
pytest
```
