# Сайт: поиск и бронирование отелей (Next.js)

Веб-клиент для трёх микросервисов: User (8001), Hotel (8002), Booking (8003).
Дизайн — в духе Яндекс Еды: жёлтый акцент `#FFDD2D`, крупные скругления, «таблетки» на карточках,
горизонтальные чипы-фильтры, страница отеля как страница ресторана (номера — «меню», бронь — «корзина»).

## Стек

| Что | Чем |
|-----|-----|
| Фреймворк | Next.js 16 (App Router), React 19, TypeScript |
| UI | [Mantine 9](https://mantine.dev) — core, dates (календарь), form, notifications; иконки Tabler |
| Данные | TanStack Query (кэш, повторы, инвалидация после брони/отмены) |
| Шрифт | Onest (кириллица) через `next/font` |

## Что умеет

- поиск свободных номеров по городу, датам и цене (`GET /hotels`), группировка по отелям, «Показать ещё»;
- страница отеля: номера с остатком **на выбранные даты** (`GET /rooms/{id}?check_in&check_out`), расчёт суммы;
- бронирование (`POST /bookings`) с заголовком `Idempotency-Key` — двойной клик не создаст две брони;
- «Мои брони» (`GET /bookings`) со статусами и отменой (`DELETE /bookings/{id}`);
- регистрация, вход, профиль (`PUT /users/{id}`), автообновление access-токена по `TOKEN_EXPIRED` через `POST /refresh`;
- раздел «Управление отелями» для роли `admin` (создание отелей и номеров в Hotel Service);
- ошибки сервисов показываются текстом из единого формата `{"error": {...}}`.

## Как ходит в API

Браузер обращается только к самому сайту: `/api/user/*`, `/api/hotel/*`, `/api/booking/*`.
Route Handler [`src/app/api/[service]/[...path]/route.ts`](src/app/api/%5Bservice%5D/%5B...path%5D/route.ts)
пересылает запрос в нужный сервис как есть (с заголовком `Authorization`). Это не API Gateway:
JWT по-прежнему проверяет каждый сервис сам. Зато не нужен CORS и внутренние адреса не видны браузеру.

Все запросы идут через **axios**:
- в браузере — инстанс `http` из [`src/lib/api.ts`](src/lib/api.ts): интерцептор подставляет
  `Authorization: Bearer …`, на `401 TOKEN_EXPIRED` обновляет токены через `/refresh` и повторяет запрос,
  любую ошибку приводит к `ApiError` единого формата;
- на сервере — прокси в микросервисы.

## Тёмная тема

Кнопка с луной/солнцем в шапке. По умолчанию тема берётся из системы, выбор запоминается в браузере.
Цвета, зависящие от темы, — CSS-переменные `--hb-*` в `src/app/globals.css` и виртуальный цвет `ink` в `src/lib/theme.ts`.

## Адреса бэкенда — файл `.env`

В git лежит только образец: `cp .env.example .env`. Без `.env` сайт берёт значения по умолчанию
(`localhost:8001–8003`, в браузере `/api`), так что для обычного запуска файл не обязателен.

| Переменная | Что это |
|---|---|
| `USER_SERVICE_URL`, `HOTEL_SERVICE_URL`, `BOOKING_SERVICE_URL` | куда прокси пересылает запросы |
| `BACKEND_TIMEOUT_MS` | тайм-аут запроса к сервису |
| `NEXT_PUBLIC_API_URL` | базовый адрес axios в браузере (по умолчанию `/api`) |
| `NEXT_PUBLIC_API_TIMEOUT_MS` | тайм-аут запроса из браузера |

Поменяли ссылку — перезапустите `npm run dev`. Свои локальные значения можно положить в `.env.local`
(он в git не попадает и важнее `.env`). `NEXT_PUBLIC_*` вшиваются при сборке, поэтому после их смены нужен `npm run build`.

## Запуск

```bash
npm install
npm run dev                  # http://localhost:3000
```

Сборка: `npm run build && npm start`. В Docker — см. `Dockerfile` и сервис `web` в корневом `docker-compose.yml`.

## Структура

```
src/
├── app/
│   ├── page.tsx, HomeView.tsx      # главная: поиск, чипы, карточки отелей
│   ├── hotels/[id]/HotelView.tsx   # отель: номера + панель брони
│   ├── bookings/page.tsx           # мои брони, отмена
│   ├── login, register, profile    # аккаунт
│   ├── admin/page.tsx              # управление отелями (admin)
│   └── api/[service]/[...path]/    # прокси к микросервисам
├── components/                     # Header, HotelCard, HotelCover, States, RequireAuth…
└── lib/
    ├── api.ts                      # типы по контрактам, axios-клиент, refresh токена
    ├── auth.tsx                    # контекст пользователя
    ├── format.ts                   # деньги, даты, склонения
    └── theme.ts                    # тема Mantine (жёлтый бренд)
```
