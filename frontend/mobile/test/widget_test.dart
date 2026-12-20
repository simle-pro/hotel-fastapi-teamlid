import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hotel_booking/data/api_client.dart';
import 'package:hotel_booking/main.dart';
import 'package:hotel_booking/state/auth_controller.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _rooms = [
  {
    'id': 1,
    'hotel_id': 1,
    'hotel_name': 'Pamir Garden',
    'city': 'Dushanbe',
    'room_type': 'standard',
    'price_per_night': 120.0,
    'currency': 'USD',
    'available_rooms': 4,
  },
  {
    'id': 2,
    'hotel_id': 2,
    'hotel_name': 'Syr Darya Inn',
    'city': 'Khujand',
    'room_type': 'standard',
    'price_per_night': 75.5,
    'currency': 'USD',
    'available_rooms': 2,
  },
];

void main() {
  setUpAll(() => initializeDateFormatting('ru'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('главная показывает отели из поиска и чипы городов', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final client = MockClient((req) async {
      final path = req.url.path;
      final body = path == '/hotels'
          ? _rooms
          : {
              'id': int.parse(path.split('/').last),
              'name': 'H',
              'city': 'Dushanbe',
              'country': 'TJ',
              'address': 'Rudaki 12',
              'description': '',
              'rating': '4.5',
            };
      return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json; charset=utf-8'});
    });
    final auth = AuthController(ApiClient(httpClient: client));
    await tester.pumpWidget(HotelBookingApp(auth: auth));
    await auth.restore();
    await tester.pumpAndSettle();

    expect(find.text('Куда поедем?'), findsOneWidget);
    expect(find.text('Pamir Garden'), findsOneWidget);
    expect(find.text('Khujand'), findsOneWidget); // чип города
    await tester.scrollUntilVisible(
      find.text('Syr Darya Inn'),
      300,
      scrollable: find.descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable)).first,
    );
    expect(find.text('Syr Darya Inn'), findsOneWidget);
    expect(find.bySemanticsLabel('Отели'), findsWidgets); // навигация

    await tester.tap(find.bySemanticsLabel('Брони'));
    await tester.pumpAndSettle();
    expect(find.text('Войдите в аккаунт'), findsOneWidget);
  });
}
