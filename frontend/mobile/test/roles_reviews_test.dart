import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotel_booking/data/api_client.dart';
import 'package:hotel_booking/data/models.dart';
import 'package:hotel_booking/state/auth_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';

String jwtWithRole(String role) {
  String part(Object o) => base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.${part({'sub': '1', 'role': role})}.sig';
}

Map<String, Object?> user(String role, {String? status}) => {
  'id': 1,
  'email': 'a@b.c',
  'first_name': null,
  'last_name': null,
  'phone': null,
  'role': role,
  'manager_status': status,
};

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('роль из JWT', () {
    expect(tokenRole(jwtWithRole('manager')), 'manager');
    expect(tokenRole('broken'), isNull);
  });

  test('User: роль менеджера и статус заявки', () {
    final pending = User.fromJson(user('guest', status: 'pending'));
    expect(pending.hasPendingRequest, isTrue);
    expect(pending.isStaff, isFalse);
    final manager = User.fromJson(user('manager', status: 'approved'));
    expect(manager.isManager && manager.isStaff, isTrue);
  });

  test('регистрация с галочкой «Я менеджер» отправляет as_manager', () async {
    Object? body;
    final api = ApiClient(
      dio: FakeBackend((req) async {
        body = req.body;
        return FakeResponse(user('guest', status: 'pending'), 201);
      }).dio,
    );
    final u = await api.register(email: 'a@b.c', password: 'Secret123!', asManager: true);
    expect((body as Map)['as_manager'], isTrue);
    expect(u.managerStatus, 'pending');
  });

  test('после одобрения заявки токен обновляется, чтобы роль совпала', () async {
    var refreshed = 0;
    final api = ApiClient(
      dio: FakeBackend((req) async {
        switch (req.path) {
          case '/login':
            return FakeResponse({'access_token': jwtWithRole('guest'), 'refresh_token': 'R1'});
          case '/refresh':
            refreshed++;
            return FakeResponse({'access_token': jwtWithRole('manager'), 'refresh_token': 'R2'});
          default:
            return FakeResponse(user('manager', status: 'approved'));
        }
      }).dio,
    );
    final auth = AuthController(api);
    await auth.login('a@b.c', 'Secret123!');
    expect(refreshed, 1);
    expect(auth.user!.isManager, isTrue);
    expect(tokenRole((await api.tokens.read())!.accessToken), 'manager');
  });

  test('мои отели, отзывы и средняя оценка разбираются из JSON', () async {
    final api = ApiClient(
      dio: FakeBackend((req) async {
        if (req.path == '/hotels/mine') {
          return const FakeResponse([
            {
              'id': 3,
              'name': 'H',
              'city': 'Dushanbe',
              'country': 'TJ',
              'address': 'A',
              'description': '',
              'rating': 4.5,
              'reviews_count': 2,
              'owner_id': 1,
              'rooms': [
                {
                  'id': 9,
                  'room_type': 'suite',
                  'price_per_night': 99.5,
                  'currency': 'USD',
                  'total_rooms': 4,
                  'available_rooms': 3,
                },
              ],
            },
          ]);
        }
        if (req.method == 'POST') {
          expect(req.body, {'rating': 5, 'comment': 'Хорошо'});
          return const FakeResponse({
            'id': 1,
            'hotel_id': 3,
            'user_id': 1,
            'author': 'a',
            'rating': 5,
            'comment': 'Хорошо',
            'created_at': '2030-01-01T00:00:00',
            'updated_at': '2030-01-01T00:00:00',
          }, 201);
        }
        return const FakeResponse({
          'error': {'code': 'REVIEW_NOT_ALLOWED', 'message': 'Сначала забронируйте', 'status': 403},
        }, 403);
      }).dio,
    );
    final mine = await api.myHotels();
    expect(mine.single.hotel.rating, 4.5);
    expect(mine.single.hotel.reviewsCount, 2);
    expect(mine.single.rooms.single.totalRooms, 4);
    final review = await api.saveReview(3, rating: 5, comment: 'Хорошо');
    expect(review.rating, 5);
    await expectLater(
      api.deleteReview(1),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'REVIEW_NOT_ALLOWED')),
    );
  });
}
