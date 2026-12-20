import 'package:flutter/foundation.dart';

/// Адреса микросервисов. Переопределяются при сборке:
///
///   flutter run --dart-define=USER_SERVICE_URL=http://192.168.1.10:8001 ...
///
/// или одним прокси (например, сайтом Next.js):
///
///   flutter run --dart-define=API_BASE=http://localhost:3000/api
///
/// Во втором случае запросы идут на `$API_BASE/user`, `$API_BASE/hotel`, `$API_BASE/booking`.
abstract final class AppConfig {
  static const _apiBase = String.fromEnvironment('API_BASE');
  static const _userUrl = String.fromEnvironment('USER_SERVICE_URL');
  static const _hotelUrl = String.fromEnvironment('HOTEL_SERVICE_URL');
  static const _bookingUrl = String.fromEnvironment('BOOKING_SERVICE_URL');

  /// Android-эмулятор видит компьютер разработчика по адресу 10.0.2.2.
  static String get _host => !kIsWeb && defaultTargetPlatform == TargetPlatform.android ? '10.0.2.2' : 'localhost';

  static String get userServiceUrl =>
      _userUrl.isNotEmpty ? _userUrl : (_apiBase.isNotEmpty ? '$_apiBase/user' : 'http://$_host:8001');

  static String get hotelServiceUrl =>
      _hotelUrl.isNotEmpty ? _hotelUrl : (_apiBase.isNotEmpty ? '$_apiBase/hotel' : 'http://$_host:8002');

  static String get bookingServiceUrl =>
      _bookingUrl.isNotEmpty ? _bookingUrl : (_apiBase.isNotEmpty ? '$_apiBase/booking' : 'http://$_host:8003');
}
