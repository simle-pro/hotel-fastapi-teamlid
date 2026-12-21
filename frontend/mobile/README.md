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
| Брони | предстоящие / все, экран брони (даты, стоимость, правило отмены), отмена с причиной | `GET /bookings`, `POST /bookings/{id}/cancel` |
| Профиль | не вошли — вход и регистрация; вошли — карточка, счётчики поездок, ближайшая поездка с отменой, заявка менеджера, список действий, личные данные, тема, адрес сервера — в том же стиле, что профиль на сайте | `POST /login`, `POST /register`, `GET /users/me`, `PUT /users/{id}`, `GET /bookings`, `POST /bookings/{id}/cancel` |
| Мои отели / Заявки | менеджер — свои отели и номера, админ — все отели и заявки менеджеров | `GET /hotels/mine`, `POST/PUT/DELETE /hotels`, `/rooms`, `/manager-requests` |
| Отзывы (на экране отеля) | оценки 1–5 и отзывы после брони | `GET/POST /hotels/{id}/reviews`, `DELETE /reviews/{id}` |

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

> Android по умолчанию запрещает HTTP без TLS. В проекте он разрешён (`android:usesCleartextTraffic="true"`
> в `android/app/src/main/AndroidManifest.xml`), чтобы APK работал с компьютером в локальной сети.
> Для настоящего релиза сервисы должны быть за HTTPS.

## Сборка APK и страница скачивания

```bash
./scripts/build_mobile.sh          # из корня проекта; нужен только Docker (образ с Flutter и Android SDK)
./scripts/build_mobile.sh --aab    # ещё и .aab для Google Play
docker compose up --build -d web   # сайт начнёт отдавать новый файл
```

Скрипт кладёт `hotel-booking.apk` и `manifest.json` в `frontend/web/public/downloads/`, их показывает страница
сайта **/download** (кнопки «Скачать» для APK, AAB, IPA). В APK зашит адрес этого компьютера в локальной сети
(`http://<IP>:3000/api`, всё через прокси сайта); другой адрес — `SERVER_URL=http://192.168.1.5:3000 ./scripts/build_mobile.sh`.
В самом приложении адрес меняется в **Профиль → Сервер** (сохраняется и важнее `.env`).
iOS (`.ipa`) собирается только на Mac с Xcode: `flutter build ipa`; готовый файл положите в
`frontend/web/public/downloads/hotel-booking.ipa` и запустите скрипт снова — он обновит `manifest.json`.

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

## Складные и широкие экраны (iPhone Duo)

Вёрстка подстраивается под доступную ширину (`lib/core/adaptive.dart`), а не под модель телефона:

- внешний экран iPhone Duo (5,4″, ≈466 pt) — обычный телефонный макет с плавающей панелью снизу;
- внутренний экран (7,6″, ≈626 pt) — панель вкладок становится вертикальной капсулой слева,
  отели показываются сеткой в две колонки, экран брони — в две колонки;
- если система сообщает о вертикальном сгибе, колонки расходятся по нему.

Проверка: `flutter test test/duo_and_cancel_test.dart` (оба размера экрана и отмена с причиной).
