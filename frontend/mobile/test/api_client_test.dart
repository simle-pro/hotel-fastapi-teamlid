import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotel_booking/data/api_client.dart';
import 'package:hotel_booking/data/models.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('ошибка в едином формате превращается в ApiException', () async {
    final api = ApiClient(
      httpClient: MockClient(
        (_) async => json({
          'error': {'code': 'ROOM_NOT_AVAILABLE', 'message': 'Нет мест', 'status': 409},
        }, 409),
      ),
    );
    await expectLater(
      api.createBooking(roomId: 1, checkIn: DateTime(2030, 1, 1), checkOut: DateTime(2030, 1, 2), idempotencyKey: 'k'),
      throwsA(
        isA<ApiException>().having((e) => e.code, 'code', 'ROOM_NOT_AVAILABLE').having((e) => e.status, 'status', 409),
      ),
    );
  });

  test('бронь отправляет Bearer-токен, Idempotency-Key и даты', () async {
    late http.Request captured;
    final api = ApiClient(
      httpClient: MockClient((req) async {
        if (req.url.path == '/login') {
          return json({'access_token': 'A1', 'refresh_token': 'R1', 'token_type': 'bearer'});
        }
        captured = req;
        return json({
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
      }),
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
    expect(captured.url.path, '/bookings');
    expect(captured.headers['Authorization'], 'Bearer A1');
    expect(captured.headers['Idempotency-Key'], 'key-1');
    expect(jsonDecode(captured.body), {'room_id': 3, 'check_in': '2030-01-01', 'check_out': '2030-01-03'});
  });

  test('TOKEN_EXPIRED → POST /refresh → повтор запроса с новым токеном', () async {
    final seen = <String>[];
    final api = ApiClient(
      httpClient: MockClient((req) async {
        seen.add('${req.method} ${req.url.path} ${req.headers['Authorization'] ?? ''}'.trim());
        switch (req.url.path) {
          case '/login':
            return json({'access_token': 'OLD', 'refresh_token': 'R', 'token_type': 'bearer'});
          case '/refresh':
            expect(jsonDecode(req.body), {'refresh_token': 'R'});
            return json({'access_token': 'NEW', 'refresh_token': 'R2', 'token_type': 'bearer'});
          default:
            if (req.headers['Authorization'] == 'Bearer OLD') {
              return json({
                'error': {'code': 'TOKEN_EXPIRED', 'message': 'expired', 'status': 401},
              }, 401);
            }
            return json(<Object>[]);
        }
      }),
    );
    await api.login('a@b.c', 'x');
    expect(await api.bookings(), isEmpty);
    expect(seen, ['POST /login', 'GET /bookings Bearer OLD', 'POST /refresh', 'GET /bookings Bearer NEW']);
    expect((await api.tokens.read())!.refreshToken, 'R2');
  });

  test('недоступный сервер → NETWORK_ERROR', () async {
    final api = ApiClient(httpClient: MockClient((_) async => throw http.ClientException('refused')));
    await expectLater(api.search(), throwsA(isA<ApiException>().having((e) => e.isNetwork, 'isNetwork', true)));
  });

  test('uuidV4 корректного формата', () {
    expect(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$').hasMatch(uuidV4()), isTrue);
    expect(isoDate(DateTime(2030, 8, 1)), '2030-08-01');
  });
}
