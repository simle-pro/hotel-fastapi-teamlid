import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotel_booking/core/format.dart' show nightsLabel;
import 'package:hotel_booking/data/api_client.dart';
import 'package:hotel_booking/data/models.dart';
import 'package:hotel_booking/l10n/l10n.dart';
import 'package:hotel_booking/main.dart';
import 'package:hotel_booking/state/auth_controller.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';

String _jwt(String role) {
  String part(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.${part({'sub': '1', 'role': role})}.sig';
}

Map<String, Object?> _thread({int unread = 1, String me = 'guest'}) => {
  'id': 5,
  'hotel_id': 1,
  'hotel_name': 'Pamir Garden',
  'guest_id': 1,
  'guest_name': 'Umed Nazarov',
  'owner_id': 7,
  'last_message': 'Здравствуйте!',
  'last_message_at': '2026-12-22T10:00:00Z',
  'created_at': '2026-12-22T09:00:00Z',
  'unread': unread,
  'me': me,
};

Map<String, Object?> _promo(int id, String code, {bool public = true}) => {
  'id': id,
  'code': code,
  'percent': 15,
  'description': 'Летняя скидка',
  'is_public': public,
  'active': true,
  'valid_until': null,
  'max_uses': null,
  'uses': 2,
  'created_at': '2026-12-22T09:00:00Z',
};

/// Бэкенд для промокодов, бонусов и чата (без WebSocket — всё через REST).
class _Backend {
  _Backend(this.role);

  final String role;
  final seen = <String, Object?>{};
  final messages = <Map<String, Object?>>[
    {
      'id': 1,
      'thread_id': 5,
      'sender_id': 7,
      'sender_role': 'staff',
      'text': 'Здравствуйте!',
      'created_at': '2026-12-22T10:00:00Z',
    },
  ];
  final promos = [_promo(1, 'SUMMER25'), _promo(2, 'VIPSECRET', public: false)];
  int unread = 1;

  Map<String, Object?> get user => {
    'id': 1,
    'email': 'umed@example.com',
    'first_name': 'Umed',
    'last_name': 'Nazarov',
    'phone': null,
    'role': role,
    'manager_status': null,
    'email_verified': true,
    'avatar_url': null,
  };

  late final fake = FakeBackend((req) async {
    seen['${req.method} ${req.path}'] = req.body;
    switch (req.path) {
      case '/login':
        return FakeResponse({'access_token': _jwt(role), 'refresh_token': 'R'});
      case '/promo-codes/public':
        return FakeResponse([
          for (final p in promos)
            if (p['is_public'] == true) p,
        ]);
      case '/promo-codes':
        if (req.method == 'POST') {
          final p = {..._promo(3, ''), ...(req.body as Map<String, Object?>), 'id': 3, 'uses': 0};
          promos.add(p);
          return FakeResponse(p, 201);
        }
        return FakeResponse(promos);
      case '/loyalty/me':
        const silver = {'code': 'silver', 'name': 'Серебро', 'min_points': 1000, 'discount_percent': 3};
        const gold = {'code': 'gold', 'name': 'Золото', 'min_points': 3000, 'discount_percent': 7};
        return const FakeResponse({
          'points': 1400,
          'trips': 3,
          'nights': 8,
          'level': silver,
          'next_level': gold,
          'points_to_next': 1600,
          'levels': [
            {'code': 'base', 'name': 'Новичок', 'min_points': 0, 'discount_percent': 0},
            silver,
            gold,
          ],
        });
      case '/waitlist':
        return const FakeResponse([]);
      case '/chats':
        return FakeResponse([_thread(unread: unread, me: role == 'guest' ? 'guest' : 'staff')]);
      case '/chats/unread':
        return FakeResponse({'unread': unread});
      case '/chats/5/messages':
        if (req.method == 'POST') {
          final m = {
            'id': messages.length + 1,
            'thread_id': 5,
            'sender_id': 1,
            'sender_role': 'guest',
            'text': (req.body as Map)['text'],
            'created_at': '2026-12-22T10:05:00Z',
          };
          messages.add(m);
          return FakeResponse(m, 201);
        }
        final after = int.parse(req.options.uri.queryParameters['after_id'] ?? '0');
        return FakeResponse([
          for (final m in messages)
            if ((m['id'] as int) > after) m,
        ]);
      case '/chats/5/read':
        unread = 0;
        return FakeResponse(_thread(unread: 0));
      case '/bookings':
        return const FakeResponse([]);
      case '/hotels':
      case '/favorites':
      case '/users/manager-requests':
        return const FakeResponse([]);
      default:
        return FakeResponse(user);
    }
  });
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<_Backend> _pumpApp(WidgetTester tester, {String role = 'guest', LocaleController? locale}) async {
  tester.view.physicalSize = const Size(430, 932) * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final backend = _Backend(role);
  final auth = AuthController(ApiClient(dio: backend.fake.dio));
  await tester.runAsync(() async {
    await auth.login('umed@example.com', 'Secret123!');
    await auth.restore();
  });
  await tester.pumpWidget(HotelBookingApp(auth: auth, locale: locale));
  await _settle(tester);
  return backend;
}

void main() {
  setUpAll(() => initializeDateFormatting('ru'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('модели: скидка в брони, промокод, бонусы', () {
    final b = Booking.fromJson({
      'id': 1,
      'user_id': 1,
      'room_id': 1,
      'check_in': '2027-01-10',
      'check_out': '2027-01-13',
      'nights': 3,
      'total_price': '288.00',
      'status': 'confirmed',
      'created_at': '2026-12-22T10:00:00Z',
      'base_price': '360.00',
      'discount': '72.00',
      'promo_code': 'VIPSECRET',
      'promo_percent': 20,
      'loyalty_percent': 0,
    });
    expect(b.discount, 72);
    expect(b.basePrice, 360);
    expect(b.discountPercent, 20);
    expect(PromoCode.fromJson(_promo(1, 'A1B')).isPublic, isTrue);
  });

  testWidgets('главная показывает только промокоды с галочкой «Показать всем»', (tester) async {
    await _pumpApp(tester);
    expect(find.text('SUMMER25'), findsOneWidget);
    expect(find.text('VIPSECRET'), findsNothing);
  });

  testWidgets('вкладка «Сообщения»: бейдж, переписка, отправка без WebSocket', (tester) async {
    final backend = await _pumpApp(tester);
    expect(find.bySemanticsLabel('Сообщения: 1 новых'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Сообщения: 1 новых'));
    await _settle(tester);
    expect(find.text('Pamir Garden'), findsOneWidget);

    await tester.tap(find.text('Pamir Garden'));
    await _settle(tester);
    expect(find.text('Здравствуйте!'), findsOneWidget);
    expect(backend.seen.containsKey('POST /chats/5/read'), isTrue);

    await tester.enterText(find.byType(TextField), 'Можно ранний заезд?');
    await tester.tap(find.byTooltip('Отправить'));
    await _settle(tester);
    expect((backend.seen['POST /chats/5/messages'] as Map)['text'], 'Можно ранний заезд?');
    expect(find.text('Можно ранний заезд?'), findsOneWidget);
  });

  testWidgets('профиль: карточка бонусов с уровнем и прогрессом', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.bySemanticsLabel('Профиль'));
    await _settle(tester);
    expect(find.bySemanticsLabel(RegExp('Бонусы за поездки: уровень Серебро, 1400')), findsOneWidget);
  });

  testWidgets('админ: панель управления и новый промокод с галочкой «Показать всем»', (tester) async {
    final backend = await _pumpApp(tester, role: 'admin');
    await tester.tap(find.bySemanticsLabel('Профиль'));
    await _settle(tester);
    await tester.scrollUntilVisible(find.text('Панель управления'), 300, scrollable: find.byType(Scrollable).first);
    // Плавающая панель вкладок закрывает низ экрана — прокручиваем ещё немного.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
    await tester.pump();
    await tester.tap(find.text('Панель управления'));
    await _settle(tester);
    expect(find.text('Новые заявки'), findsOneWidget);

    await tester.scrollUntilVisible(find.text('Промокоды'), 200, scrollable: find.byType(Scrollable).last);
    await tester.tap(find.text('Промокоды'));
    await _settle(tester);
    expect(find.text('VIPSECRET'), findsOneWidget);
    expect(find.text('Скрытый'), findsOneWidget);

    await tester.tap(find.text('Новый промокод'));
    await _settle(tester);
    await tester.enterText(find.widgetWithText(TextFormField, 'Код'), 'winter10');
    await tester.tap(find.text('Показать промокод всем'));
    await tester.pump();
    await tester.ensureVisible(find.text('Создать'));
    await tester.tap(find.text('Создать'));
    await _settle(tester);
    final body = backend.seen['POST /promo-codes'] as Map;
    expect(body['code'], 'WINTER10');
    expect(body['is_public'], isTrue);
    expect(find.text('WINTER10'), findsOneWidget);
  });

  test('адрес WebSocket строится от Booking Service', () async {
    final api = ApiClient(dio: _Backend('guest').fake.dio);
    await api.tokens.write(const TokenPair(accessToken: 'abc', refreshToken: 'r'));
    final uri = await api.chatSocketUri();
    expect(uri!.scheme, anyOf('ws', 'wss'));
    expect(uri.path, endsWith('/ws/chat'));
    expect(uri.queryParameters['token'], 'abc');
    expect(isoDate(DateTime(2027, 1, 2)), '2027-01-02');
  });

  testWidgets('язык: переключение на английский и таджикский в профиле', (tester) async {
    final locale = LocaleController();
    addTearDown(() => locale.set(AppLang.ru));
    await _pumpApp(tester, locale: locale);
    await tester.tap(find.bySemanticsLabel('Профиль'));
    await _settle(tester);
    await tester.scrollUntilVisible(find.text('English'), 300, scrollable: find.byType(Scrollable).first);
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
    await tester.pump();
    await tester.tap(find.text('English'));
    await _settle(tester);
    expect(locale.lang, AppLang.en);
    expect(find.bySemanticsLabel('Profile'), findsOneWidget);
    expect(tr('Мои брони'), 'My bookings');
    expect(nightsLabel(3), '3 nights');

    await locale.set(AppLang.tg);
    await _settle(tester);
    expect(find.bySemanticsLabel('Профил'), findsOneWidget);
    expect(nightsLabel(3), '3 шаб');
  });
}
