import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotel_booking/core/format.dart';
import 'package:hotel_booking/data/api_client.dart';
import 'package:hotel_booking/main.dart';
import 'package:hotel_booking/state/auth_controller.dart';
import 'package:hotel_booking/ui/screens/shell.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';

String _jwt() {
  String part(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.${part({'sub': '1', 'role': 'guest'})}.sig';
}

Map<String, Object?> _booking(int id, {String status = 'confirmed', int inDays = 10, String? reason}) {
  final checkIn = today().add(Duration(days: inDays));
  return {
    'id': id,
    'user_id': 1,
    'room_id': 10 + id,
    'check_in': isoDate(checkIn),
    'check_out': isoDate(checkIn.add(const Duration(days: 3))),
    'nights': 3,
    'total_price': 360.0,
    'status': status,
    'created_at': '2026-12-01T10:00:00Z',
    'hotel_id': id,
    'hotel_name': 'Hotel $id',
    'room_type': 'deluxe',
    'price_per_night': 120.0,
    'currency': 'USD',
    'cancelled_at': status == 'cancelled' ? '2026-12-02T10:00:00Z' : null,
    'cancel_reason': reason,
    'cancel_until': isoDate(checkIn.subtract(const Duration(days: 1))),
    'can_cancel': status != 'cancelled',
  };
}

/// Бэкенд с вошедшим гостем и двумя бронями; запоминает тело запроса отмены.
class _Backend {
  final bookings = [_booking(1), _booking(2, status: 'cancelled', reason: 'Изменились планы')];
  Object? cancelBody;

  late final fake = FakeBackend((req) async {
    switch (req.path) {
      case '/login':
        return FakeResponse({'access_token': _jwt(), 'refresh_token': 'R'});
      case '/bookings':
        return FakeResponse(bookings);
      case '/bookings/1/cancel':
        cancelBody = req.body;
        bookings[0] = _booking(1, status: 'cancelled', reason: (req.body as Map)['reason'] as String?);
        return FakeResponse(bookings[0]);
      case '/hotels':
        return const FakeResponse([]);
      default:
        return const FakeResponse({
          'id': 1,
          'email': 'umed@example.com',
          'first_name': 'Umed',
          'last_name': 'Nazarov',
          'phone': '+992900000000',
          'role': 'guest',
          'manager_status': null,
        });
    }
  });
}

/// Даёт «сети» (Dio в реальном времени) ответить и дорисовывает кадры анимаций.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<_Backend> _pumpApp(WidgetTester tester, Size logical) async {
  tester.view.physicalSize = logical * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final backend = _Backend();
  final auth = AuthController(ApiClient(dio: backend.fake.dio));
  await tester.runAsync(() async {
    await auth.login('umed@example.com', 'Secret123!');
    await auth.restore();
  });
  await tester.pumpWidget(HotelBookingApp(auth: auth));
  await _settle(tester);
  return backend;
}

// iPhone Duo: внешний экран 1398×2034 px и внутренний 1878×2670 px при @3x.
const duoOuter = Size(466, 678);
const duoInner = Size(626, 890);

void main() {
  setUpAll(() => initializeDateFormatting('ru'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('отмена брони с причиной из списка броней', (tester) async {
    final backend = await _pumpApp(tester, const Size(390, 844));
    await tester.tap(find.bySemanticsLabel('Брони'));
    await _settle(tester);
    expect(find.text('Hotel 1'), findsOneWidget);
    expect(find.textContaining('Бесплатная отмена до'), findsOneWidget);

    await tester.tap(find.text('Отменить'));
    await _settle(tester);
    expect(find.text('Отменить бронь?'), findsOneWidget);
    await tester.tap(find.text('Ошибся с датами'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Отменить бронь'));
    await _settle(tester);

    expect(backend.cancelBody, {'reason': 'Ошибся с датами'});
    await tester.tap(find.text('Все'));
    await _settle(tester);
    expect(find.text('Причина: Ошибся с датами'), findsOneWidget);
  });

  testWidgets('детали брони открываются по нажатию и показывают правило отмены', (tester) async {
    await _pumpApp(tester, const Size(390, 844));
    await tester.tap(find.bySemanticsLabel('Брони'));
    await _settle(tester);
    await tester.tap(find.text('Hotel 1'));
    await _settle(tester);
    expect(find.text('Бронь'), findsOneWidget);
    expect(find.text('Бесплатная отмена'), findsOneWidget);
    expect(find.text('Открыть отель'), findsOneWidget);
  });

  for (final (name, size, wide) in [('внешний', duoOuter, false), ('внутренний', duoInner, true)]) {
    testWidgets('iPhone Duo, $name экран: профиль без переполнений', (tester) async {
      await _pumpApp(tester, size);
      await tester.tap(find.bySemanticsLabel('Профиль'));
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('Umed Nazarov'), findsOneWidget);
      expect(find.text('Личные данные'), findsOneWidget);
      expect(find.text('Мои брони'), findsWidgets);
      // На развёрнутом экране вкладки — вертикальная капсула слева.
      final bar = tester.widget<InstagramTabBar>(find.byType(InstagramTabBar));
      expect(bar.vertical, wide);
      expect(tester.getCenter(find.byType(InstagramTabBar)).dx < size.width / 2, wide);
    });
  }
}
