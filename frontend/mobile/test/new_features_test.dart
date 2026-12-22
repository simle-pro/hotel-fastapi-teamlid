import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotel_booking/core/format.dart';
import 'package:hotel_booking/core/photo_picker.dart';
import 'package:hotel_booking/data/api_client.dart';
import 'package:hotel_booking/data/models.dart';
import 'package:hotel_booking/main.dart';
import 'package:hotel_booking/state/auth_controller.dart';
import 'package:hotel_booking/ui/screens/auth_screens.dart';
import 'package:hotel_booking/ui/screens/stats_screen.dart';
import 'package:hotel_booking/ui/widgets/common.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';

String _jwt(String role) {
  String part(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.${part({'sub': '1', 'role': role})}.sig';
}

Map<String, Object?> _booking(int id, {int inDays = 10}) {
  final checkIn = today().add(Duration(days: inDays));
  return {
    'id': id,
    'user_id': 1,
    'room_id': 10 + id,
    'check_in': isoDate(checkIn),
    'check_out': isoDate(checkIn.add(const Duration(days: 3))),
    'nights': 3,
    'total_price': 360.0,
    'status': 'confirmed',
    'created_at': '2026-12-01T10:00:00Z',
    'hotel_id': id,
    'hotel_name': 'Hotel $id',
    'room_type': 'deluxe',
    'price_per_night': 120.0,
    'currency': 'USD',
    'cancel_until': isoDate(checkIn.subtract(const Duration(days: 1))),
    'can_cancel': true,
  };
}

Map<String, Object?> _hotel(int id) => {
  'id': id,
  'name': 'Favorite $id',
  'city': 'Dushanbe',
  'country': 'TJ',
  'address': 'Rudaki 1',
  'description': '',
  'rating': 4.5,
  'reviews_count': 2,
  'owner_id': 7,
  'amenities': ['wifi', 'pool'],
  'photos': <String>[],
};

/// Бэкенд: гость с неподтверждённым email, одной бронью и двумя отелями в избранном.
class _Backend {
  _Backend({this.role = 'guest'});

  final String role;
  bool verified = false;
  final favorites = [_hotel(1), _hotel(2)];
  final seen = <String, Object?>{};

  Map<String, Object?> get user => {
    'id': 1,
    'email': 'umed@example.com',
    'first_name': 'Umed',
    'last_name': 'Nazarov',
    'phone': null,
    'role': role,
    'manager_status': null,
    'email_verified': verified,
    'avatar_url': avatar,
  };

  String? avatar;

  late final fake = FakeBackend((req) async {
    seen['${req.method} ${req.path}'] = req.body;
    switch (req.path) {
      case '/users/me/avatar':
        avatar = req.method == 'PUT' ? '/avatars/${'a' * 32}.jpg' : null;
        return FakeResponse(user);
      case '/login':
        return FakeResponse({'access_token': _jwt(role), 'refresh_token': 'R'});
      case '/bookings':
        return FakeResponse([_booking(1)]);
      case '/favorites':
        return FakeResponse(favorites);
      case '/hotels/2/favorite':
        favorites.removeWhere((h) => h['id'] == 2);
        return const FakeResponse(null, 204);
      case '/users/me/verify-email/send':
        return const FakeResponse({'message': 'ok'});
      case '/users/me/verify-email':
        verified = true;
        return FakeResponse(user);
      case '/password/forgot':
      case '/password/reset':
        return const FakeResponse({'message': 'ok'});
      case '/bookings/stats':
        return FakeResponse({
          'total': 4,
          'confirmed': 3,
          'cancelled': 1,
          'pending': 0,
          'upcoming': 2,
          'nights': 9,
          'cancel_rate': 0.25,
          'revenue': [
            {'currency': 'USD', 'amount': '1080.00'},
          ],
          'top_hotels': [
            {'hotel_id': 1, 'hotel_name': 'Pamir Garden', 'bookings': 3, 'nights': 9},
          ],
          'last_30_days': [
            for (var i = 0; i < 30; i++)
              {
                'day': isoDate(today().subtract(Duration(days: 29 - i))),
                'bookings': i % 3,
                'cancelled': i % 5 == 0 ? 1 : 0,
              },
          ],
          'cancel_reasons': [
            {'reason': 'Изменились планы', 'count': 1},
          ],
        });
      case '/hotels':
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

Future<(_Backend, AuthController)> _pumpApp(WidgetTester tester, Size logical, {String role = 'guest'}) async {
  tester.view.physicalSize = logical * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final backend = _Backend(role: role);
  final auth = AuthController(ApiClient(dio: backend.fake.dio));
  await tester.runAsync(() async {
    await auth.login('umed@example.com', 'Secret123!');
    await auth.restore();
  });
  await tester.pumpWidget(HotelBookingApp(auth: auth));
  await _settle(tester);
  return (backend, auth);
}

const duoOuter = Size(466, 678);
const duoInner = Size(626, 890);

void main() {
  setUpAll(() => initializeDateFormatting('ru'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('модели читают новые поля', () {
    final hotel = Hotel.fromJson({
      ..._hotel(1),
      'photos': ['https://x/1.jpg', 'https://x/2.jpg'],
    });
    expect(hotel.amenities, ['wifi', 'pool']);
    expect(hotel.cover, 'https://x/1.jpg');
    final review = Review.fromJson({
      'id': 1,
      'hotel_id': 1,
      'user_id': 2,
      'author': 'A',
      'rating': 5,
      'comment': '',
      'updated_at': '2026-12-01T10:00:00Z',
      'reply': 'Спасибо!',
      'reply_at': '2026-12-02T10:00:00Z',
    });
    expect(review.reply, 'Спасибо!');
    final booking = Booking.fromJson({..._booking(1), 'rescheduled_at': '2026-12-03T10:00:00Z'});
    expect(booking.rescheduledAt, isNotNull);
    expect(booking.canReschedule(today()), isTrue);
    expect(User.fromJson({'id': 1, 'email': 'a@b.c'}).emailVerified, isTrue);
  });

  testWidgets('профиль: подтверждение email кодом и избранное', (tester) async {
    final (backend, _) = await _pumpApp(tester, const Size(390, 844));
    await tester.tap(find.bySemanticsLabel('Профиль'));
    await _settle(tester);

    expect(find.text('Подтвердите email'), findsOneWidget);
    expect(find.text('Favorite 1'), findsOneWidget);
    expect(find.text('Favorite 2'), findsOneWidget);
    expect(find.text('Безопасность'), findsOneWidget);

    await tester.tap(find.text('Получить код'));
    await _settle(tester);
    expect(backend.seen.containsKey('POST /users/me/verify-email/send'), isTrue);
    await tester.enterText(find.byType(CodeField), '123456');
    await _settle(tester);
    expect(backend.seen['POST /users/me/verify-email'], {'code': '123456'});
    expect(find.text('Подтвердите email'), findsNothing);
    expect(find.text('Email подтверждён'), findsWidgets);

    // Убрать отель из избранного сердечком.
    final heart = find.byWidgetPredicate((w) => w is FavoriteHeart && w.hotelId == 2);
    await tester.ensureVisible(heart);
    await tester.pump();
    await tester.tap(heart);
    await _settle(tester);
    expect(backend.seen.containsKey('DELETE /hotels/2/favorite'), isTrue);
    expect(find.text('Favorite 2'), findsNothing);
  });

  testWidgets('бронь: чек для заселения', (tester) async {
    await _pumpApp(tester, const Size(390, 844));
    await tester.tap(find.bySemanticsLabel('Брони'));
    await _settle(tester);
    await tester.tap(find.text('Hotel 1'));
    await _settle(tester);
    expect(find.text('Изменить даты'), findsOneWidget);
    await tester.ensureVisible(find.text('чек для заселения'));
    await tester.pump();
    await tester.tap(find.text('чек для заселения'));
    await _settle(tester);
    expect(find.text('№ 1'), findsOneWidget);
    expect(find.text('Umed Nazarov'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('восстановление пароля: email → код и новый пароль', (tester) async {
    final (backend, auth) = await _pumpApp(tester, const Size(390, 844));
    await tester.runAsync(auth.logout);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
    navigator.push(MaterialPageRoute<void>(builder: (_) => const ForgotPasswordScreen()));
    await _settle(tester);

    await tester.enterText(find.byType(TextFormField).first, 'umed@example.com');
    await tester.tap(find.text('Получить код'));
    await _settle(tester);
    expect(backend.seen['POST /password/forgot'], {'email': 'umed@example.com'});

    await tester.enterText(find.byType(CodeField), '654321');
    await tester.enterText(find.byType(TextFormField).last, 'NewSecret1');
    await tester.tap(find.text('Сменить пароль'));
    await _settle(tester);
    expect(backend.seen['POST /password/reset'], {
      'email': 'umed@example.com',
      'code': '654321',
      'new_password': 'NewSecret1',
    });
  });

  for (final (name, size) in [('внешний', duoOuter), ('внутренний', duoInner)]) {
    testWidgets('iPhone Duo, $name экран: статистика админа без переполнений', (tester) async {
      await _pumpApp(tester, size, role: 'admin');
      final navigator = tester.state<NavigatorState>(find.byType(Navigator).first);
      navigator.push(MaterialPageRoute<void>(builder: (_) => const StatsScreen()));
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('25%'), findsOneWidget);
      expect(find.text('Pamir Garden'), findsOneWidget);
      expect(find.text('Изменились планы'), findsOneWidget);
    });
  }

  testWidgets('профиль: фото профиля из галереи загружается файлом', (tester) async {
    PhotoPicker.instance = _FakePicker();
    addTearDown(() => PhotoPicker.instance = const PhotoPicker());
    final (backend, auth) = await _pumpApp(tester, const Size(390, 844));
    await tester.tap(find.bySemanticsLabel('Профиль'));
    await _settle(tester);

    await tester.tap(find.bySemanticsLabel('Фото профиля. Изменить'));
    await _settle(tester);
    await tester.tap(find.text('Выбрать из галереи'));
    await _settle(tester);

    expect(backend.seen['PUT /users/me/avatar'], _FakePicker.jpeg);
    expect(auth.user!.avatarUrl, startsWith('/avatars/'));
    expect(find.text('Фото профиля обновлено'), findsOneWidget);
  });
}

class _FakePicker extends PhotoPicker {
  static final jpeg = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3]);

  @override
  Future<Uint8List?> pickOne({PhotoSource source = PhotoSource.gallery, double maxSide = 1600}) async => jpeg;

  @override
  Future<List<Uint8List>> pickMany({required int limit}) async => [jpeg];
}
