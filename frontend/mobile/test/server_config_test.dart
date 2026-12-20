import 'package:flutter_test/flutter_test.dart';
import 'package:hotel_booking/core/config.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppConfig.setForTest({'USER_SERVICE_URL': 'http://192.168.0.9:8001'});
  });

  test('адрес сервера дополняется схемой и /api', () {
    expect(AppConfig.normalizeServer('192.168.1.5:3000'), 'http://192.168.1.5:3000/api');
    expect(AppConfig.normalizeServer('http://host:3000/'), 'http://host:3000/api');
    expect(AppConfig.normalizeServer('https://hotels.example/api'), 'https://hotels.example/api');
    expect(AppConfig.normalizeServer('  '), '');
  });

  test('введённый в приложении сервер важнее .env и сохраняется', () async {
    await AppConfig.setServer('192.168.1.5:3000');
    expect(AppConfig.userServiceUrl, 'http://192.168.1.5:3000/api/user');
    expect(AppConfig.bookingServiceUrl, 'http://192.168.1.5:3000/api/booking');
    expect((await SharedPreferences.getInstance()).getString('hb.server'), 'http://192.168.1.5:3000/api');

    await AppConfig.setServer('');
    expect(AppConfig.userServiceUrl, 'http://192.168.0.9:8001');
    expect((await SharedPreferences.getInstance()).getString('hb.server'), isNull);
  });
}
