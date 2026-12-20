# Мобильное приложение (Flutter + Dart)

Клиент для трёх микросервисов: User (8001), Hotel (8002), Booking (8003). Только Flutter и Dart,
из пакетов — `dio` (аналог axios), `shared_preferences`, `intl` (и `material_ui` — в Flutter 3.50 Material вынесен в отдельный пакет).
Состояние — встроенные `ChangeNotifier` + `InheritedNotifier`, без сторонних state-менеджеров.

Дизайн — в духе Яндекс Еды: жёлтый `#FFDD2D`, крупные скругления, серые чипы-фильтры,
нижняя навигация, страница отеля как страница ресторана: номера — «меню», внизу — жёлтая кнопка брони с суммой.

## Экраны

| Вкладка / экран | Что делает | API |
|---|---|---|
| Отели | поиск по городу, датам, цене; чипы городов; карточки отелей | `GET /hotels`, `GET /hotels/{id}` |
| Отель | номера с остатком на выбранные даты, выбор, бронирование | `GET /hotels/{id}/rooms`, `GET /rooms/{id}?check_in&check_out`, `POST /bookings` |
| Брони | предстоящие / все, отмена | `GET /bookings`, `DELETE /bookings/{id}` |
| Профиль | вход, регистрация, редактирование, выход | `POST /login`, `POST /register`, `GET /users/me`, `PUT /users/{id}` |

- Токены хранятся в `shared_preferences`; при `TOKEN_EXPIRED` клиент сам вызывает `POST /refresh` и повторяет запрос.
- `POST /bookings` отправляется с `Idempotency-Key`: повторное нажатие или ретрай не создаст вторую бронь.
- Ошибки показываются текстом из единого формата `{"error": {"code", "message", "status"}}`.

## Тёмная тема

По умолчанию тема берётся из системы. В **Профиле → Тема** можно выбрать «Авто», «Светлая» или «Тёмная»,
выбор запоминается. Цвета, зависящие от темы, — в `AppPalette` (`lib/core/theme.dart`), берутся через `context.palette`.

## Запуск

```bash
cp .env.example .env               # один раз: адреса бэкенда (файл в git не хранится)
flutter pub get
flutter run                       # Android-эмулятор → http://10.0.2.2:800x, iOS-симулятор → localhost
```

Адреса бэкенда лежат в файле `.env` (образец — [`.env.example`](.env.example)) — поменяйте ссылки и перезапустите `flutter run`:

```dotenv
USER_SERVICE_URL=http://localhost:8001
HOTEL_SERVICE_URL=http://localhost:8002
BOOKING_SERVICE_URL=http://localhost:8003
# или всё через прокси сайта (frontend/web):
# API_BASE=http://localhost:3000/api
API_TIMEOUT=20
```

`.env` подключён как ассет и читается при старте (`AppConfig.load()`). `localhost` на Android-эмуляторе
сам заменяется на `10.0.2.2`; для телефона в одной Wi-Fi сети укажите IP компьютера, например `http://192.168.1.10:8001`.
Разовое переопределение без правки файла: `flutter run --dart-define=USER_SERVICE_URL=...`.

Запросы отправляет **Dio** (`lib/data/api_client.dart`): интерцепторы подставляют Bearer-токен,
на `401 TOKEN_EXPIRED` обновляют токены через `/refresh` и повторяют запрос, ошибки приводят к `ApiException`.

> Android по умолчанию запрещает HTTP без TLS. Для локальной разработки в debug-сборке это разрешено
> (`android/app/src/debug/AndroidManifest.xml`), для релиза сервисы должны быть за HTTPS.

## Проверка

```bash
flutter analyze   # без замечаний
flutter test      # модели, форматирование, API-клиент (ошибки, refresh, Idempotency-Key), виджет-тест главной
```

## Структура

```
lib/
├── main.dart                 # запуск, тема, локаль ru
├── core/                     # config (адреса), theme (цвета), format (деньги, даты, склонения)
├── data/                     # models (контракты 4.1–4.3), api_client (Dio, токены, ошибки)
├── state/                    # AuthController + AppScope
└── ui/
    ├── screens/              # shell (навигация), home, hotel, bookings, profile, auth
    └── widgets/common.dart   # обложка, «таблетки», чипы, пустые состояния
```
