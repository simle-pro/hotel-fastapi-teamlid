import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Адреса бэкенда из файла `.env` в корне приложения.
///
/// Файл входит в ассеты, поэтому достаточно поменять в нём ссылки и перезапустить
/// `flutter run`. Значение из `--dart-define=KEY=...` важнее файла (удобно для CI).
abstract final class AppConfig {
  static Map<String, String> _env = const {};

  /// Адрес сервера, введённый в приложении («Профиль → Сервер»). Важнее всех остальных настроек.
  static String _server = '';
  static const _serverKey = 'hb.server';

  /// Читает `.env` и сохранённый адрес сервера. Вызывается один раз в `main()` до `runApp`.
  static Future<void> load() async {
    try {
      _env = parseEnv(await rootBundle.loadString('.env'));
    } catch (_) {
      _env = const {};
    }
    try {
      _server = (await SharedPreferences.getInstance()).getString(_serverKey) ?? '';
    } catch (_) {
      _server = '';
    }
  }

  /// Привести ввод к виду `http://host:3000/api`: добавить схему и `/api` (прокси сайта).
  static String normalizeServer(String input) {
    var url = input.trim().replaceFirst(RegExp(r'/+$'), '');
    if (url.isEmpty) return '';
    if (!url.contains('://')) url = 'http://$url';
    if (!url.endsWith('/api')) url = '$url/api';
    return url;
  }

  /// Сохранить адрес сервера (пустая строка — вернуть адрес из сборки).
  static Future<void> setServer(String input) async {
    _server = normalizeServer(input);
    final prefs = await SharedPreferences.getInstance();
    if (_server.isEmpty) {
      await prefs.remove(_serverKey);
    } else {
      await prefs.setString(_serverKey, _server);
    }
  }

  /// Введённый вручную адрес (пусто — не задан).
  static String get customServer => _server;

  /// Адрес, с которым сейчас работает приложение (для показа в профиле).
  static String get serverLabel => _server.isNotEmpty ? _server : userServiceUrl.replaceFirst(RegExp(r'/user$'), '');

  /// Для тестов: подставить значения без файла.
  @visibleForTesting
  static void setForTest(Map<String, String> env, {String server = ''}) {
    _env = env;
    _server = server;
  }

  /// Разбор формата `KEY=value`: пустые строки и `#`-комментарии пропускаются, кавычки снимаются.
  static Map<String, String> parseEnv(String text) {
    final result = <String, String>{};
    for (final raw in text.split('\n')) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('#')) continue;
      final i = line.indexOf('=');
      if (i <= 0) continue;
      var value = line.substring(i + 1).trim();
      if (value.length >= 2 && (value[0] == '"' || value[0] == "'") && value.endsWith(value[0])) {
        value = value.substring(1, value.length - 1);
      }
      result[line.substring(0, i).trim()] = value;
    }
    return result;
  }

  static const _defines = {
    'API_BASE': String.fromEnvironment('API_BASE'),
    'USER_SERVICE_URL': String.fromEnvironment('USER_SERVICE_URL'),
    'HOTEL_SERVICE_URL': String.fromEnvironment('HOTEL_SERVICE_URL'),
    'BOOKING_SERVICE_URL': String.fromEnvironment('BOOKING_SERVICE_URL'),
    'API_TIMEOUT': String.fromEnvironment('API_TIMEOUT'),
  };

  static String _get(String key) {
    final fromDefine = _defines[key] ?? '';
    return fromDefine.isNotEmpty ? fromDefine : (_env[key] ?? '');
  }

  static bool get _isAndroid => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Android-эмулятор видит компьютер разработчика по адресу 10.0.2.2, а не localhost.
  static String _fixHost(String url) =>
      _isAndroid ? url.replaceFirst(RegExp(r'//(localhost|127\.0\.0\.1)(?=[:/]|$)'), '//10.0.2.2') : url;

  /// Порядок: адрес из приложения → `--dart-define` с адресом сервиса → `API_BASE` (прокси) →
  /// адрес сервиса из `.env` → localhost.
  static String _service(String key, String proxyPath, int port) {
    if (_server.isNotEmpty) return '$_server/$proxyPath';
    final fromDefine = _defines[key] ?? '';
    final base = _get('API_BASE');
    final fromFile = _env[key] ?? '';
    final url = fromDefine.isNotEmpty
        ? fromDefine
        : base.isNotEmpty
        ? '${base.replaceFirst(RegExp(r'/$'), '')}/$proxyPath'
        : fromFile.isNotEmpty
        ? fromFile
        : 'http://localhost:$port';
    return _fixHost(url.replaceFirst(RegExp(r'/$'), ''));
  }

  static String get userServiceUrl => _service('USER_SERVICE_URL', 'user', 8001);
  static String get hotelServiceUrl => _service('HOTEL_SERVICE_URL', 'hotel', 8002);
  static String get bookingServiceUrl => _service('BOOKING_SERVICE_URL', 'booking', 8003);

  /// Ссылка для картинки: фото, загруженные с диска на сайте, приходят как /media/… (Hotel
  /// Service) и /avatars/… (User Service) — дополняем адресом сервиса. Внешние ссылки — как есть.
  static String mediaUrl(String url) {
    if (url.startsWith('/media/')) return '$hotelServiceUrl$url';
    if (url.startsWith('/avatars/')) return '$userServiceUrl$url';
    return url;
  }

  static Duration get timeout => Duration(seconds: int.tryParse(_get('API_TIMEOUT')) ?? 20);
}
