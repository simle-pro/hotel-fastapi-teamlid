# Запуск Hotel Service

Из каталога `services/hotel-service` создайте окружение Python 3.12 и установите зависимости.

```bash
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements-dev.txt
cp .env.example .env
```

В `.env` укажите адрес отдельной базы PostgreSQL в `DATABASE_URL`. У пользователя базы должны быть права на создание таблиц. Возьмите значение `JWT_SECRET_KEY` из конфигурации User Service и задайте общий с Booking Service `BOOKING_SERVICE_TOKEN`. Для кэширования укажите `REDIS_URL`. Без Redis поиск обращается к PostgreSQL.

```bash
alembic upgrade head
python -m app.seed
uvicorn app.main:app --port 8002
```

Swagger UI доступен по адресу `http://localhost:8002/docs`. С демоданными запрос ниже возвращает доступные категории номеров в Душанбе по возрастанию идентификатора.

```bash
curl 'http://localhost:8002/hotels?city=Dushanbe&max_price=150&page=1'
```

## Интеграция

Для создания, изменения и удаления отелей и номеров передайте в заголовке `Authorization: Bearer <access_token>` access-токен администратора из `POST /login` User Service. Сервисы используют HS256. Гость может читать каталог. Истёкший токен даёт HTTP 401 с кодом `TOKEN_EXPIRED`, refresh-токен даёт HTTP 401 с кодом `INVALID_TOKEN`, а запись от имени гостя даёт HTTP 403.

Booking Service получает цену и остаток через `GET /rooms/{id}?check_in=2030-06-01&check_out=2030-06-03`. Ночь выезда свободна для следующего бронирования. Для занятия номера передайте сервисный токен и постоянный UUID бронирования.

```bash
curl -X PATCH http://localhost:8002/rooms/1/availability \
  -H "Authorization: Bearer ${BOOKING_SERVICE_TOKEN}" \
  -H 'Content-Type: application/json' \
  -d '{"booking_key":"a833d584-3e47-43cd-92ff-fb17b5435100","delta":-1,"check_in":"2030-06-01","check_out":"2030-06-03"}'
```

Для отмены передайте тот же ключ и даты с `delta=1`. Повтор успешного запроса сохраняет остаток. При одновременных попытках занять последний номер один запрос получает HTTP 200, остальные бронирования получают HTTP 409.

## Проверка

Запустите `python -m pytest -q` из каталога сервиса с тестовыми PostgreSQL и Redis. Каждый тест каталога создаёт временную схему PostgreSQL. Проверка кэша требует работающего Redis и проверяет, что повторный поиск выполняет ноль SQL-запросов.

На версии User Service из коммита `77a0557` миграция и загрузка демоданных прошли успешно. Все пять тестов Hotel Service прошли с PostgreSQL и Redis. В сквозном HTTP-тесте администратор вошёл через `POST /login` User Service (HTTP 200). Запрос `POST /hotels` с полученным access-токеном создал отель (HTTP 201), а с refresh-токеном вернул HTTP 401.
