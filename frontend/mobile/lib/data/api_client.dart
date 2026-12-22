import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/config.dart';
import 'models.dart';

import 'package:hotel_booking/l10n/l10n.dart';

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

/// Клиент трёх микросервисов на Dio (аналог axios). Gateway в проекте нет —
/// приложение ходит в каждый сервис напрямую, адреса берутся из `.env` (см. [AppConfig]).
///
/// Интерцепторы Dio:
/// * подставляют `Authorization: Bearer <access_token>`;
/// * на `401 TOKEN_EXPIRED` обновляют пару токенов через `POST /refresh` и повторяют запрос;
/// * превращают любую ошибку в [ApiException] единого формата.
class ApiClient {
  ApiClient({Dio? dio, TokenStorage? tokens, this.onSessionExpired})
    : dio = dio ?? Dio(),
      tokens = tokens ?? TokenStorage() {
    this.dio.options
      ..connectTimeout = AppConfig.timeout
      ..receiveTimeout = AppConfig.timeout
      ..sendTimeout = AppConfig.timeout
      ..responseType = ResponseType.json
      ..headers['Accept'] = 'application/json';
    this.dio.interceptors.add(InterceptorsWrapper(onRequest: _attachToken, onError: _refreshOnExpired));
  }

  final Dio dio;
  final TokenStorage tokens;
  void Function()? onSessionExpired;
  Future<bool>? _refreshing;

  static const _noAuth = 'noAuth';
  static const _retried = 'retried';

  String _base(Service s) => switch (s) {
    Service.user => AppConfig.userServiceUrl,
    Service.hotel => AppConfig.hotelServiceUrl,
    Service.booking => AppConfig.bookingServiceUrl,
  };

  Future<void> _attachToken(RequestOptions options, RequestInterceptorHandler handler) async {
    if (options.extra[_noAuth] != true) {
      final token = (await tokens.read())?.accessToken;
      if (token != null) options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  Future<void> _refreshOnExpired(DioException error, ErrorInterceptorHandler handler) async {
    final options = error.requestOptions;
    final expired = error.response?.statusCode == 401 && _errorCode(error.response?.data) == 'TOKEN_EXPIRED';
    if (expired && options.extra[_noAuth] != true && options.extra[_retried] != true && await _refresh()) {
      try {
        options.extra[_retried] = true;
        options.headers['Authorization'] = 'Bearer ${(await tokens.read())!.accessToken}';
        return handler.resolve(await dio.fetch<dynamic>(options));
      } on DioException catch (e) {
        return handler.next(e);
      }
    }
    handler.next(error);
  }

  Future<dynamic> request(
    Service service,
    String method,
    String path, {
    Object? body,
    Map<String, Object?>? query,
    Map<String, String>? headers,
    bool auth = true,
  }) async {
    try {
      final response = await dio.request<dynamic>(
        '${_base(service)}$path',
        data: body,
        queryParameters: query == null
            ? null
            : {
                for (final e in query.entries)
                  if (e.value != null && '${e.value}'.isNotEmpty) e.key: '${e.value}',
              },
        options: Options(method: method, headers: headers, extra: {_noAuth: !auth}),
      );
      return response.data == '' ? null : response.data;
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  static String? _errorCode(Object? data) {
    if (data is Map && data['error'] is Map) return (data['error'] as Map)['code'] as String?;
    return null;
  }

  ApiException _toApiException(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return ApiException('NETWORK_ERROR', tr('Сервер не отвечает. Попробуйте ещё раз'), 0);
      case DioExceptionType.connectionError:
        return ApiException('NETWORK_ERROR', tr('Нет соединения с сервером'), 0);
      default:
        break;
    }
    final response = e.response;
    if (response == null) return ApiException('NETWORK_ERROR', tr('Нет соединения с сервером'), 0);
    final status = response.statusCode ?? 0;
    final data = response.data;
    if (data is Map && data['error'] is Map) {
      final err = data['error'] as Map;
      return ApiException(
        err['code'] as String? ?? 'HTTP_ERROR',
        // Сообщение сервера по-русски — ключ словаря, переводим на язык приложения.
        tr(err['message'] as String? ?? 'Ошибка {0}', [status]),
        err['status'] as int? ?? status,
      );
    }
    return ApiException('HTTP_ERROR', tr('Ошибка сервера ({0})', [status]), status);
  }

  /// Получить новую пару токенов (например, когда админ сменил роль пользователя).
  Future<bool> refreshTokens() => _refresh();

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
    bool asManager = false,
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
        if (asManager) 'as_manager': true,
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

  /// Фото профиля с телефона: тело запроса — сам файл (JPEG после сжатия).
  Future<User> uploadAvatar(Uint8List bytes) async => User.fromJson(
    await request(Service.user, 'PUT', '/users/me/avatar', body: bytes, headers: _imageHeaders(bytes))
        as Map<String, dynamic>,
  );

  Future<User> deleteAvatar() async =>
      User.fromJson(await request(Service.user, 'DELETE', '/users/me/avatar') as Map<String, dynamic>);

  static Map<String, String> _imageHeaders(Uint8List bytes) => {
    Headers.contentTypeHeader: 'image/jpeg',
    Headers.contentLengthHeader: '${bytes.length}',
  };

  /// Подать заявку на роль менеджера.
  Future<User> requestManager() async =>
      User.fromJson(await request(Service.user, 'POST', '/users/me/manager-request') as Map<String, dynamic>);

  /// Заявки менеджеров (только админ). status: pending / approved / rejected / all.
  Future<List<User>> managerRequests({String status = 'pending'}) async {
    final data = await request(Service.user, 'GET', '/manager-requests', query: {'status': status});
    return [for (final u in data as List) User.fromJson(u as Map<String, dynamic>)];
  }

  Future<User> decideManager(int userId, {required bool approve}) async => User.fromJson(
    await request(Service.user, 'POST', '/manager-requests/$userId/${approve ? 'approve' : 'reject'}')
        as Map<String, dynamic>,
  );

  /// Отправить код подтверждения на email текущего пользователя.
  Future<void> sendVerification() => request(Service.user, 'POST', '/users/me/verify-email/send');

  Future<User> verifyEmail(String code) async => User.fromJson(
    await request(Service.user, 'POST', '/users/me/verify-email', body: {'code': code}) as Map<String, dynamic>,
  );

  /// Код для сброса пароля. Ответ одинаковый, есть такой email или нет.
  Future<void> forgotPassword(String email) =>
      request(Service.user, 'POST', '/password/forgot', body: {'email': email}, auth: false);

  Future<void> resetPassword({required String email, required String code, required String newPassword}) => request(
    Service.user,
    'POST',
    '/password/reset',
    body: {'email': email, 'code': code, 'new_password': newPassword},
    auth: false,
  );

  Future<void> changePassword(String current, String newPassword) => request(
    Service.user,
    'POST',
    '/users/me/password',
    body: {'current_password': current, 'new_password': newPassword},
  );

  Future<void> deleteAccount(String password) =>
      request(Service.user, 'POST', '/users/me/delete', body: {'password': password});

  // ---------- Hotel Service ----------

  Future<List<Hotel>> favorites() async {
    final data = await request(Service.hotel, 'GET', '/favorites');
    return [for (final h in data as List) Hotel.fromJson(h as Map<String, dynamic>)];
  }

  Future<void> setFavorite(int hotelId, {required bool favorite}) =>
      request(Service.hotel, favorite ? 'PUT' : 'DELETE', '/hotels/$hotelId/favorite');

  /// Ответ владельца отеля на отзыв; пустой [text] удаляет ответ.
  Future<Review> replyReview(int reviewId, String text) async => Review.fromJson(
    await request(
      Service.hotel,
      text.trim().isEmpty ? 'DELETE' : 'PUT',
      '/reviews/$reviewId/reply',
      body: text.trim().isEmpty ? null : {'text': text.trim()},
    ) as Map<String, dynamic>,
  );

  /// «Мои отели»: менеджеру — свои, админу — все (с номерами).
  Future<List<MyHotel>> myHotels() async {
    final data = await request(Service.hotel, 'GET', '/hotels/mine');
    return [for (final h in data as List) MyHotel.fromJson(h as Map<String, dynamic>)];
  }

  /// Создать (id == null) или изменить отель. Поля: name, city, country, address, description,
  /// amenities (список кодов) и photos (список ссылок).
  Future<Hotel> saveHotel(Map<String, Object> data, {int? id}) async => Hotel.fromJson(
    await request(Service.hotel, id == null ? 'POST' : 'PUT', id == null ? '/hotels' : '/hotels/$id', body: data)
        as Map<String, dynamic>,
  );

  /// Фото отеля с телефона → ссылка /media/<файл> для поля photos.
  Future<String> uploadHotelPhoto(Uint8List bytes) async {
    final data = await request(Service.hotel, 'POST', '/uploads', body: bytes, headers: _imageHeaders(bytes));
    return (data as Map<String, dynamic>)['url'] as String;
  }

  Future<void> deleteHotel(int id) => request(Service.hotel, 'DELETE', '/hotels/$id');

  /// Создать номер в отеле [hotelId] или изменить номер [roomId].
  Future<void> saveRoom(Map<String, Object> data, {int? hotelId, int? roomId}) => request(
    Service.hotel,
    roomId == null ? 'POST' : 'PUT',
    roomId == null ? '/hotels/$hotelId/rooms' : '/rooms/$roomId',
    body: data,
  );

  Future<void> deleteRoom(int id) => request(Service.hotel, 'DELETE', '/rooms/$id');

  Future<List<Review>> reviews(int hotelId) async {
    final data = await request(Service.hotel, 'GET', '/hotels/$hotelId/reviews', auth: false);
    return [for (final r in data as List) Review.fromJson(r as Map<String, dynamic>)];
  }

  /// Оставить или изменить свой отзыв (только после брони в этом отеле).
  Future<Review> saveReview(int hotelId, {required int rating, String comment = ''}) async => Review.fromJson(
    await request(Service.hotel, 'POST', '/hotels/$hotelId/reviews', body: {'rating': rating, 'comment': comment})
        as Map<String, dynamic>,
  );

  Future<void> deleteReview(int id) => request(Service.hotel, 'DELETE', '/reviews/$id');

  Future<List<Room>> search({
    String? city,
    DateTime? checkIn,
    DateTime? checkOut,
    num? maxPrice,
    List<String> amenities = const [],
    String sort = 'default',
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
        'amenities': amenities.isEmpty ? null : amenities.join(','),
        'sort': sort == 'default' ? null : sort,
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
    String? promoCode,
  }) async {
    final data = await request(
      Service.booking,
      'POST',
      '/bookings',
      body: {'room_id': roomId, 'check_in': isoDate(checkIn), 'check_out': isoDate(checkOut), 'promo_code': ?promoCode},
      headers: {'Idempotency-Key': idempotencyKey},
    );
    return Booking.fromJson(data as Map<String, dynamic>);
  }

  Future<List<Booking>> bookings() async {
    final data = await request(Service.booking, 'GET', '/bookings');
    return [for (final b in data as List) Booking.fromJson(b as Map<String, dynamic>)];
  }

  /// Отмена брони; [reason] необязательна и сохраняется в брони и письме гостю.
  Future<Booking> cancelBooking(int id, {String? reason}) async {
    final data = await request(
      Service.booking,
      'POST',
      '/bookings/$id/cancel',
      body: {'reason': (reason == null || reason.trim().isEmpty) ? null : reason.trim()},
    );
    return Booking.fromJson(data as Map<String, dynamic>);
  }

  /// Перенос дат: номер занимается на новые даты, старые освобождаются.
  Future<Booking> rescheduleBooking(int id, DateTime checkIn, DateTime checkOut) async {
    final data = await request(
      Service.booking,
      'POST',
      '/bookings/$id/reschedule',
      body: {'check_in': isoDate(checkIn), 'check_out': isoDate(checkOut)},
    );
    return Booking.fromJson(data as Map<String, dynamic>);
  }

  Future<BookingStats> bookingStats() async =>
      BookingStats.fromJson(await request(Service.booking, 'GET', '/bookings/stats') as Map<String, dynamic>);

  // ---------- Промокоды, бонусы, лист ожидания ----------

  /// Промокоды с галочкой «Показать всем» (без входа).
  Future<List<PromoCode>> publicPromos() async {
    final data = await request(Service.booking, 'GET', '/promo-codes/public', auth: false);
    return [for (final p in data as List) PromoCode.fromJson(p as Map<String, dynamic>)];
  }

  /// Проверить промокод перед бронированием (422 PROMO_CODE_INVALID, если не подходит).
  Future<PromoCode> checkPromo(String code) async => PromoCode.fromJson(
    await request(Service.booking, 'GET', '/promo-codes/check', query: {'code': code.trim()}) as Map<String, dynamic>,
  );

  Future<List<PromoCode>> promoCodes() async {
    final data = await request(Service.booking, 'GET', '/promo-codes');
    return [for (final p in data as List) PromoCode.fromJson(p as Map<String, dynamic>)];
  }

  /// Создать (id == null) или изменить промокод. Поля: code, percent, description, is_public,
  /// active, valid_until, max_uses.
  Future<PromoCode> savePromo(Map<String, Object?> data, {int? id}) async => PromoCode.fromJson(
    await request(
      Service.booking,
      id == null ? 'POST' : 'PATCH',
      id == null ? '/promo-codes' : '/promo-codes/$id',
      body: data,
    ) as Map<String, dynamic>,
  );

  Future<void> deletePromo(int id) => request(Service.booking, 'DELETE', '/promo-codes/$id');

  Future<Loyalty> loyalty() async =>
      Loyalty.fromJson(await request(Service.booking, 'GET', '/loyalty/me') as Map<String, dynamic>);

  Future<WaitlistEntry> joinWaitlist(int roomId, DateTime checkIn, DateTime checkOut) async => WaitlistEntry.fromJson(
    await request(
      Service.booking,
      'POST',
      '/waitlist',
      body: {'room_id': roomId, 'check_in': isoDate(checkIn), 'check_out': isoDate(checkOut)},
    ) as Map<String, dynamic>,
  );

  Future<List<WaitlistEntry>> waitlist() async {
    final data = await request(Service.booking, 'GET', '/waitlist');
    return [for (final w in data as List) WaitlistEntry.fromJson(w as Map<String, dynamic>)];
  }

  Future<void> leaveWaitlist(int id) => request(Service.booking, 'DELETE', '/waitlist/$id');

  // ---------- Чат с отелем ----------

  Future<List<ChatThread>> chats() async {
    final data = await request(Service.booking, 'GET', '/chats');
    return [for (final t in data as List) ChatThread.fromJson(t as Map<String, dynamic>)];
  }

  Future<int> chatUnread() async =>
      ((await request(Service.booking, 'GET', '/chats/unread') as Map<String, dynamic>)['unread'] as int?) ?? 0;

  Future<ChatThread> startChat(int hotelId) async => ChatThread.fromJson(
    await request(Service.booking, 'POST', '/chats', body: {'hotel_id': hotelId}) as Map<String, dynamic>,
  );

  Future<List<ChatMessage>> chatMessages(int threadId, {int afterId = 0}) async {
    final data = await request(Service.booking, 'GET', '/chats/$threadId/messages', query: {'after_id': afterId});
    return [for (final m in data as List) ChatMessage.fromJson(m as Map<String, dynamic>)];
  }

  Future<ChatMessage> sendChatMessage(int threadId, String text) async => ChatMessage.fromJson(
    await request(Service.booking, 'POST', '/chats/$threadId/messages', body: {'text': text}) as Map<String, dynamic>,
  );

  Future<void> markChatRead(int threadId) => request(Service.booking, 'POST', '/chats/$threadId/read');

  /// Адрес WebSocket чата: `ws://booking-service/ws/chat?token=access_token`.
  Future<Uri?> chatSocketUri() async {
    final token = (await tokens.read())?.accessToken;
    if (token == null) return null;
    final base = Uri.parse(AppConfig.bookingServiceUrl);
    return base.replace(
      scheme: base.scheme == 'https' ? 'wss' : 'ws',
      path: '${base.path.replaceAll(RegExp(r'/$'), '')}/ws/chat',
      queryParameters: {'token': token},
    );
  }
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
