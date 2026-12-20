import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config.dart';
import 'models.dart';

/// Ошибка в едином формате сервисов (ТЗ, раздел 3.6).
class ApiException implements Exception {
  const ApiException(this.code, this.message, this.status);

  final String code;
  final String message;
  final int status;

  bool get isNetwork => code == 'NETWORK_ERROR';

  @override
  String toString() => message;
}

/// Хранение пары JWT между запусками приложения.
class TokenStorage {
  static const _key = 'hb.tokens';

  TokenPair? _cached;
  bool _loaded = false;

  Future<TokenPair?> read() async {
    if (_loaded) return _cached;
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    _cached = raw == null ? null : TokenPair.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    _loaded = true;
    return _cached;
  }

  Future<void> write(TokenPair? tokens) async {
    final prefs = await SharedPreferences.getInstance();
    _cached = tokens;
    _loaded = true;
    if (tokens == null) {
      await prefs.remove(_key);
    } else {
      await prefs.setString(
        _key,
        jsonEncode({'access_token': tokens.accessToken, 'refresh_token': tokens.refreshToken}),
      );
    }
  }
}

enum Service { user, hotel, booking }

/// Клиент трёх микросервисов. Gateway в проекте нет — приложение ходит в каждый сервис напрямую.
class ApiClient {
  ApiClient({http.Client? httpClient, TokenStorage? tokens, this.onSessionExpired})
    : _http = httpClient ?? http.Client(),
      tokens = tokens ?? TokenStorage();

  final http.Client _http;
  final TokenStorage tokens;
  void Function()? onSessionExpired;
  Future<bool>? _refreshing;

  static const _timeout = Duration(seconds: 20);

  String _base(Service s) => switch (s) {
    Service.user => AppConfig.userServiceUrl,
    Service.hotel => AppConfig.hotelServiceUrl,
    Service.booking => AppConfig.bookingServiceUrl,
  };

  Future<dynamic> request(
    Service service,
    String method,
    String path, {
    Object? body,
    Map<String, Object?>? query,
    Map<String, String>? headers,
    bool auth = true,
  }) async {
    final uri = Uri.parse('${_base(service)}$path').replace(
      queryParameters: query == null
          ? null
          : {
              for (final e in query.entries)
                if (e.value != null && '${e.value}'.isNotEmpty) e.key: '${e.value}',
            },
    );

    Future<http.Response> send() async {
      final token = auth ? (await tokens.read())?.accessToken : null;
      final req = http.Request(method, uri)
        ..headers.addAll({
          'Accept': 'application/json',
          if (body != null) 'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
          ...?headers,
        });
      if (body != null) req.body = jsonEncode(body);
      try {
        return await http.Response.fromStream(await _http.send(req).timeout(_timeout));
      } on TimeoutException {
        throw const ApiException('NETWORK_ERROR', 'Сервер не отвечает. Попробуйте ещё раз', 0);
      } on http.ClientException {
        throw const ApiException('NETWORK_ERROR', 'Нет соединения с сервером', 0);
      }
    }

    var response = await send();
    // Любой сервис может ответить TOKEN_EXPIRED: обновляем пару токенов и повторяем запрос.
    if (response.statusCode == 401 && auth && _errorCode(response) == 'TOKEN_EXPIRED') {
      if (await _refresh()) response = await send();
    }
    return _parse(response);
  }

  String? _errorCode(http.Response r) {
    try {
      return ((jsonDecode(utf8.decode(r.bodyBytes)) as Map)['error'] as Map)['code'] as String?;
    } catch (_) {
      return null;
    }
  }

  dynamic _parse(http.Response r) {
    final text = utf8.decode(r.bodyBytes);
    final dynamic data = text.isEmpty ? null : _tryJson(text);
    if (r.statusCode >= 200 && r.statusCode < 300) return data;
    if (data is Map && data['error'] is Map) {
      final e = data['error'] as Map;
      throw ApiException(
        e['code'] as String? ?? 'HTTP_ERROR',
        e['message'] as String? ?? 'Ошибка ${r.statusCode}',
        e['status'] as int? ?? r.statusCode,
      );
    }
    throw ApiException('HTTP_ERROR', 'Ошибка сервера (${r.statusCode})', r.statusCode);
  }

  dynamic _tryJson(String text) {
    try {
      return jsonDecode(text);
    } catch (_) {
      return null;
    }
  }

  Future<bool> _refresh() {
    return _refreshing ??= () async {
      try {
        final current = await tokens.read();
        if (current == null) return false;
        final data = await request(
          Service.user,
          'POST',
          '/refresh',
          body: {'refresh_token': current.refreshToken},
          auth: false,
        );
        await tokens.write(TokenPair.fromJson(data as Map<String, dynamic>));
        return true;
      } on ApiException {
        await tokens.write(null);
        onSessionExpired?.call();
        return false;
      } finally {
        _refreshing = null;
      }
    }();
  }

  // ---------- User Service ----------

  Future<TokenPair> login(String email, String password) async {
    final data = await request(
      Service.user,
      'POST',
      '/login',
      body: {'email': email, 'password': password},
      auth: false,
    );
    final pair = TokenPair.fromJson(data as Map<String, dynamic>);
    await tokens.write(pair);
    return pair;
  }

  Future<User> register({
    required String email,
    required String password,
    String? firstName,
    String? lastName,
    String? phone,
  }) async {
    final data = await request(
      Service.user,
      'POST',
      '/register',
      body: {
        'email': email,
        'password': password,
        if (firstName != null && firstName.isNotEmpty) 'first_name': firstName,
        if (lastName != null && lastName.isNotEmpty) 'last_name': lastName,
        if (phone != null && phone.isNotEmpty) 'phone': phone,
      },
      auth: false,
    );
    return User.fromJson(data as Map<String, dynamic>);
  }

  Future<User> me() async => User.fromJson(await request(Service.user, 'GET', '/users/me') as Map<String, dynamic>);

  Future<User> updateUser(int id, {String? firstName, String? lastName, String? phone}) async {
    final data = await request(
      Service.user,
      'PUT',
      '/users/$id',
      body: {
        'first_name': (firstName?.isEmpty ?? true) ? null : firstName,
        'last_name': (lastName?.isEmpty ?? true) ? null : lastName,
        'phone': (phone?.isEmpty ?? true) ? null : phone,
      },
    );
    return User.fromJson(data as Map<String, dynamic>);
  }

  // ---------- Hotel Service ----------

  Future<List<Room>> search({
    String? city,
    DateTime? checkIn,
    DateTime? checkOut,
    num? maxPrice,
    int page = 1,
    int pageSize = 60,
  }) async {
    final data = await request(
      Service.hotel,
      'GET',
      '/hotels',
      query: {
        'city': city,
        'check_in': checkIn == null ? null : isoDate(checkIn),
        'check_out': checkOut == null ? null : isoDate(checkOut),
        'max_price': maxPrice,
        'page': page,
        'page_size': pageSize,
      },
      auth: false,
    );
    return [for (final r in data as List) Room.fromJson(r as Map<String, dynamic>)];
  }

  Future<Hotel> hotel(int id) async =>
      Hotel.fromJson(await request(Service.hotel, 'GET', '/hotels/$id', auth: false) as Map<String, dynamic>);

  Future<List<Room>> hotelRooms(int hotelId) async {
    final data = await request(Service.hotel, 'GET', '/hotels/$hotelId/rooms', auth: false);
    return [for (final r in data as List) Room.fromJson(r as Map<String, dynamic>)];
  }

  Future<Room> room(int id, DateTime checkIn, DateTime checkOut) async {
    final data = await request(
      Service.hotel,
      'GET',
      '/rooms/$id',
      query: {'check_in': isoDate(checkIn), 'check_out': isoDate(checkOut)},
      auth: false,
    );
    return Room.fromJson(data as Map<String, dynamic>);
  }

  // ---------- Booking Service ----------

  Future<Booking> createBooking({
    required int roomId,
    required DateTime checkIn,
    required DateTime checkOut,
    required String idempotencyKey,
  }) async {
    final data = await request(
      Service.booking,
      'POST',
      '/bookings',
      body: {'room_id': roomId, 'check_in': isoDate(checkIn), 'check_out': isoDate(checkOut)},
      headers: {'Idempotency-Key': idempotencyKey},
    );
    return Booking.fromJson(data as Map<String, dynamic>);
  }

  Future<List<Booking>> bookings() async {
    final data = await request(Service.booking, 'GET', '/bookings');
    return [for (final b in data as List) Booking.fromJson(b as Map<String, dynamic>)];
  }

  Future<Booking> cancelBooking(int id) async =>
      Booking.fromJson(await request(Service.booking, 'DELETE', '/bookings/$id') as Map<String, dynamic>);
}

String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// UUID v4 для заголовка Idempotency-Key.
String uuidV4() {
  final rnd = Random.secure();
  final b = List<int>.generate(16, (_) => rnd.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}
