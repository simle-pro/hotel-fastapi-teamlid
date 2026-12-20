import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hotel_booking/core/config.dart';
import 'package:hotel_booking/data/api_client.dart';
import 'package:hotel_booking/data/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('ошибка в едином формате превращается в ApiException', () async {
    final api = ApiClient(
      dio: FakeBackend(
        (_) async => const FakeResponse({
          'error': {'code': 'ROOM_NOT_AVAILABLE', 'message': 'Нет мест', 'status': 409},
        }, 409),
      ).dio,
    );
    await expectLater(
      api.createBooking(roomId: 1, checkIn: DateTime(2030, 1, 1), checkOut: DateTime(2030, 1, 2), idempotencyKey: 'k'),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', 'ROOM_NOT_AVAILABLE').having((e) => e.status, 'status', 409),
      ),
    );
  });

  test('бронь отправляет Bearer-токен, Idempotency-Key и даты', () async {
    late SeenRequest captured;
    final api = ApiClient(
      dio: FakeBackend((req) async {
        if (req.path == '/login') {
          return const FakeResponse({'access_token': 'A1', 'refresh_token': 'R1', 'token_type': 'bearer'});
        }
        captured = req;
        return const FakeResponse({
          'id': 7,
          'user_id': 1,
          'room_id': 3,
          'check_in': '2030-01-01',
          'check_out': '2030-01-03',
          'nights': 2,
          'total_price': 240.0,
          'status': 'confirmed',
          'created_at': '2030-01-01T00:00:00Z',
        }, 201);
      }).dio,
    );
    await api.login('a@b.c', 'Secret123!');
    final booking = await api.createBooking(
      roomId: 3,
      checkIn: DateTime(2030, 1, 1),
      checkOut: DateTime(2030, 1, 3),
      idempotencyKey: 'key-1',
    );
    expect(booking.status, BookingStatus.confirmed);
    expect(captured.method, 'POST');
    expect(captured.path, '/bookings');
    expect(captured.header('Authorization'), 'Bearer A1');
    expect(captured.header('Idempotency-Key'), 'key-1');
    expect(captured.body, {'room_id': 3, 'check_in': '2030-01-01', 'check_out': '2030-01-03'});
  });

  test('TOKEN_EXPIRED → POST /refresh → повтор запроса с новым токеном', () async {
    final seen = <String>[];
    final api = ApiClient(
      dio: FakeBackend((req) async {
        seen.add('${req.method} ${req.path} ${req.header('Authorization') ?? ''}'.trim());
        switch (req.path) {
          case '/login':
            return const FakeResponse({'access_token': 'OLD', 'refresh_token': 'R', 'token_type': 'bearer'});
          case '/refresh':
            expect(req.body, {'refresh_token': 'R'});
            return const FakeResponse({'access_token': 'NEW', 'refresh_token': 'R2', 'token_type': 'bearer'});
          default:
            if (req.header('Authorization') == 'Bearer OLD') {
              return const FakeResponse({
                'error': {'code': 'TOKEN_EXPIRED', 'message': 'expired', 'status': 401},
              }, 401);
            }
            return const FakeResponse(<Object>[]);
        }
      }).dio,
    );
    await api.login('a@b.c', 'x');
    expect(await api.bookings(), isEmpty);
    expect(seen, ['POST /login', 'GET /bookings Bearer OLD', 'POST /refresh', 'GET /bookings Bearer NEW']);
    expect((await api.tokens.read())!.refreshToken, 'R2');
  });

  test('refresh не удался → сессия сброшена, ошибка без зависания', () async {
    var expired = false;
    final api = ApiClient(
      dio: FakeBackend((req) async {
        if (req.path == '/login') {
          return const FakeResponse({'access_token': 'OLD', 'refresh_token': 'R', 'token_type': 'bearer'});
        }
        final code = req.path == '/refresh' ? 'INVALID_TOKEN' : 'TOKEN_EXPIRED';
        return FakeResponse({
          'error': {'code': code, 'message': 'no', 'status': 401},
        }, 401);
      }).dio,
      onSessionExpired: () => expired = true,
    );
    await api.login('a@b.c', 'x');
    await expectLater(api.bookings(), throwsA(isA<ApiException>().having((e) => e.code, 'code', 'TOKEN_EXPIRED')));
    expect(expired, isTrue);
    expect(await api.tokens.read(), isNull);
  });

  test('недоступный сервер → NETWORK_ERROR', () async {
    final api = ApiClient(dio: DownBackend().dio);
    await expectLater(api.search(), throwsA(isA<ApiException>().having((e) => e.isNetwork, 'isNetwork', true)));
  });

  test('адреса из .env: прямые ссылки, API_BASE и комментарии', () {
    final env = AppConfig.parseEnv('''
# комментарий
USER_SERVICE_URL=http://10.1.1.1:8001/
API_BASE="https://hotels.example/api"

API_TIMEOUT=7
''');
    expect(env['USER_SERVICE_URL'], 'http://10.1.1.1:8001/');
    expect(env['API_BASE'], 'https://hotels.example/api');
    AppConfig.setForTest(env);
    addTearDown(() => AppConfig.setForTest(const {}));
    // API_BASE (прокси) важнее прямых ссылок из файла.
    expect(AppConfig.userServiceUrl, 'https://hotels.example/api/user');
    expect(AppConfig.hotelServiceUrl, 'https://hotels.example/api/hotel');
    expect(AppConfig.bookingServiceUrl, 'https://hotels.example/api/booking');
    expect(AppConfig.timeout, const Duration(seconds: 7));

    AppConfig.setForTest(AppConfig.parseEnv('HOTEL_SERVICE_URL=http://10.1.1.1:8002'));
    expect(AppConfig.hotelServiceUrl, 'http://10.1.1.1:8002');
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(AppConfig.userServiceUrl, 'http://localhost:8001');
    debugDefaultTargetPlatformOverride = TargetPlatform.android; // эмулятор: localhost → 10.0.2.2
    expect(AppConfig.userServiceUrl, 'http://10.0.2.2:8001');
    debugDefaultTargetPlatformOverride = null;
  });

  test('uuidV4 корректного формата', () {
    expect(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$').hasMatch(uuidV4()), isTrue);
    expect(isoDate(DateTime(2030, 8, 1)), '2030-08-01');
  });
}
