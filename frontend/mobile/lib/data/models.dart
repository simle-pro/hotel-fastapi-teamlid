/// Модели по контрактам ТЗ (раздел 4) и docs/api-contracts.md.
library;

import 'package:hotel_booking/l10n/l10n.dart';

double _toDouble(Object? v) => switch (v) {
  num n => n.toDouble(),
  String s => double.tryParse(s) ?? 0,
  _ => 0,
};

DateTime _date(Object? v) => DateTime.parse(v as String);

class User {
  const User({
    required this.id,
    required this.email,
    this.firstName,
    this.lastName,
    this.phone,
    this.role = 'guest',
    this.managerStatus,
    this.emailVerified = true,
    this.avatarUrl,
  });

  factory User.fromJson(Map<String, dynamic> json) => User(
    id: json['id'] as int,
    email: json['email'] as String,
    firstName: json['first_name'] as String?,
    lastName: json['last_name'] as String?,
    phone: json['phone'] as String?,
    role: json['role'] as String? ?? 'guest',
    managerStatus: json['manager_status'] as String?,
    emailVerified: json['email_verified'] as bool? ?? true,
    avatarUrl: json['avatar_url'] as String?,
  );

  final int id;
  final String email;
  final String? firstName;
  final String? lastName;
  final String? phone;
  final String role;

  /// Заявка на роль менеджера: pending / approved / rejected, null — не подавалась.
  final String? managerStatus;

  /// Email подтверждён кодом из письма (старые аккаунты считаются подтверждёнными).
  final bool emailVerified;

  /// Фото профиля, загруженное на сайте (/avatars/…), null — показываем инициалы.
  final String? avatarUrl;

  bool get isAdmin => role == 'admin';
  bool get isManager => role == 'manager';

  /// Может управлять отелями: менеджер — своими, админ — всеми.
  bool get isStaff => isAdmin || isManager;
  bool get hasPendingRequest => managerStatus == 'pending';

  String get displayName {
    final name = [firstName, lastName].where((s) => s != null && s.isNotEmpty).join(' ');
    return name.isEmpty ? email : name;
  }

  String get initials => (firstName?.isNotEmpty ?? false ? firstName! : email)[0].toUpperCase();
}

class TokenPair {
  const TokenPair({required this.accessToken, required this.refreshToken});

  factory TokenPair.fromJson(Map<String, dynamic> json) =>
      TokenPair(accessToken: json['access_token'] as String, refreshToken: json['refresh_token'] as String);

  final String accessToken;
  final String refreshToken;
}

/// Контракт 4.2: категория номеров в конкретном отеле.
class Room {
  const Room({
    required this.id,
    required this.hotelId,
    required this.hotelName,
    required this.city,
    required this.roomType,
    required this.pricePerNight,
    required this.currency,
    required this.availableRooms,
  });

  factory Room.fromJson(Map<String, dynamic> json) => Room(
    id: json['id'] as int,
    hotelId: json['hotel_id'] as int,
    hotelName: json['hotel_name'] as String,
    city: json['city'] as String,
    roomType: json['room_type'] as String,
    pricePerNight: _toDouble(json['price_per_night']),
    currency: json['currency'] as String,
    availableRooms: json['available_rooms'] as int,
  );

  final int id;
  final int hotelId;
  final String hotelName;
  final String city;
  final String roomType;
  final double pricePerNight;
  final String currency;
  final int availableRooms;
}

class Hotel {
  const Hotel({
    required this.id,
    required this.name,
    required this.city,
    required this.country,
    required this.address,
    required this.description,
    required this.rating,
    this.reviewsCount = 0,
    this.ownerId,
    this.amenities = const [],
    this.photos = const [],
  });

  factory Hotel.fromJson(Map<String, dynamic> json) => Hotel(
    id: json['id'] as int,
    name: json['name'] as String,
    city: json['city'] as String,
    country: json['country'] as String? ?? '',
    address: json['address'] as String? ?? '',
    description: json['description'] as String? ?? '',
    rating: _toDouble(json['rating']),
    reviewsCount: json['reviews_count'] as int? ?? 0,
    ownerId: json['owner_id'] as int?,
    amenities: [for (final a in json['amenities'] as List? ?? []) a as String],
    photos: [for (final p in json['photos'] as List? ?? []) p as String],
  );

  final int id;
  final String name;
  final String city;
  final String country;
  final String address;
  final String description;

  /// Средняя оценка гостей (0 — отзывов нет).
  final double rating;
  final int reviewsCount;
  final int? ownerId;

  /// Коды удобств (подписи — в core/amenities.dart).
  final List<String> amenities;

  /// Ссылки на фото, первая — обложка.
  final List<String> photos;

  String? get cover => photos.isEmpty ? null : photos.first;
}

/// Номер в разделе «Мои отели»: вместимость и сколько из неё сдаётся.
class RoomAdmin {
  const RoomAdmin({
    required this.id,
    required this.roomType,
    required this.pricePerNight,
    required this.currency,
    required this.totalRooms,
    required this.availableRooms,
  });

  factory RoomAdmin.fromJson(Map<String, dynamic> json) => RoomAdmin(
    id: json['id'] as int,
    roomType: json['room_type'] as String,
    pricePerNight: _toDouble(json['price_per_night']),
    currency: json['currency'] as String,
    totalRooms: json['total_rooms'] as int,
    availableRooms: json['available_rooms'] as int,
  );

  final int id;
  final String roomType;
  final double pricePerNight;
  final String currency;
  final int totalRooms;
  final int availableRooms;
}

/// Отель менеджера (GET /hotels/mine) вместе с номерами.
class MyHotel {
  const MyHotel(this.hotel, this.rooms);

  factory MyHotel.fromJson(Map<String, dynamic> json) => MyHotel(Hotel.fromJson(json), [
    for (final r in json['rooms'] as List? ?? []) RoomAdmin.fromJson(r as Map<String, dynamic>),
  ]);

  final Hotel hotel;
  final List<RoomAdmin> rooms;
}

/// Отзыв гостя об отеле (оценка 1–5 и текст).
class Review {
  const Review({
    required this.id,
    required this.hotelId,
    required this.userId,
    required this.author,
    required this.rating,
    required this.comment,
    required this.updatedAt,
    this.reply,
    this.replyAt,
  });

  factory Review.fromJson(Map<String, dynamic> json) => Review(
    id: json['id'] as int,
    hotelId: json['hotel_id'] as int,
    userId: json['user_id'] as int,
    author: json['author'] as String? ?? '',
    rating: json['rating'] as int,
    comment: json['comment'] as String? ?? '',
    updatedAt: _date(json['updated_at']),
    reply: json['reply'] as String?,
    replyAt: json['reply_at'] == null ? null : _date(json['reply_at']).toLocal(),
  );

  final int id;
  final int hotelId;
  final int userId;
  final String author;
  final int rating;
  final String comment;
  final DateTime updatedAt;

  /// Ответ владельца отеля (или администратора).
  final String? reply;
  final DateTime? replyAt;
}

enum BookingStatus {
  pending('Обрабатывается'),
  confirmed('Подтверждена'),
  cancelled('Отменена');

  const BookingStatus(this._label);
  final String _label;

  /// Подпись статуса на текущем языке.
  String get label => tr(_label);

  static BookingStatus parse(String value) =>
      values.firstWhere((s) => s.name == value, orElse: () => BookingStatus.pending);
}

/// Контракт 4.3 + дополнительные поля Booking Service.
class Booking {
  const Booking({
    required this.id,
    required this.userId,
    required this.roomId,
    required this.checkIn,
    required this.checkOut,
    required this.nights,
    required this.totalPrice,
    required this.status,
    required this.createdAt,
    this.hotelId,
    this.hotelName,
    this.roomType,
    this.pricePerNight,
    this.currency,
    this.cancelledAt,
    this.cancelReason,
    this.cancelUntil,
    this.serverCanCancel,
    this.rescheduledAt,
    this.basePrice,
    this.discount = 0,
    this.promoCode,
    this.promoPercent = 0,
    this.loyaltyPercent = 0,
  });

  factory Booking.fromJson(Map<String, dynamic> json) => Booking(
    id: json['id'] as int,
    userId: json['user_id'] as int,
    roomId: json['room_id'] as int,
    checkIn: _date(json['check_in']),
    checkOut: _date(json['check_out']),
    nights: json['nights'] as int,
    totalPrice: _toDouble(json['total_price']),
    status: BookingStatus.parse(json['status'] as String),
    createdAt: _date(json['created_at']),
    hotelId: json['hotel_id'] as int?,
    hotelName: json['hotel_name'] as String?,
    roomType: json['room_type'] as String?,
    pricePerNight: json['price_per_night'] == null ? null : _toDouble(json['price_per_night']),
    currency: json['currency'] as String?,
    cancelledAt: json['cancelled_at'] == null ? null : _date(json['cancelled_at']).toLocal(),
    cancelReason: json['cancel_reason'] as String?,
    cancelUntil: json['cancel_until'] == null ? null : _date(json['cancel_until']),
    serverCanCancel: json['can_cancel'] as bool?,
    rescheduledAt: json['rescheduled_at'] == null ? null : _date(json['rescheduled_at']).toLocal(),
    basePrice: json['base_price'] == null ? null : _toDouble(json['base_price']),
    discount: json['discount'] == null ? 0 : _toDouble(json['discount']),
    promoCode: json['promo_code'] as String?,
    promoPercent: json['promo_percent'] as int? ?? 0,
    loyaltyPercent: json['loyalty_percent'] as int? ?? 0,
  );

  final int id;
  final int userId;
  final int roomId;
  final DateTime checkIn;
  final DateTime checkOut;
  final int nights;
  final double totalPrice;
  final BookingStatus status;
  final DateTime createdAt;
  final int? hotelId;
  final String? hotelName;
  final String? roomType;
  final double? pricePerNight;
  final String? currency;

  /// Когда и почему бронь отменена (null, пока активна).
  final DateTime? cancelledAt;
  final String? cancelReason;

  /// Последний день бесплатной отмены (присылает Booking Service; иначе — накануне заезда).
  final DateTime? cancelUntil;

  /// Готовое решение сервера «можно отменить сейчас» (старые версии сервиса его не присылают).
  final bool? serverCanCancel;

  /// Когда гость последний раз переносил даты.
  final DateTime? rescheduledAt;

  /// Скидки: цена без скидки, сумма скидки, промокод и процент за уровень бонусов.
  final double? basePrice;
  final double discount;
  final String? promoCode;
  final int promoPercent;
  final int loyaltyPercent;

  /// Итоговый процент скидки (промокод + бонусы, не больше 50).
  int get discountPercent => (promoPercent + loyaltyPercent).clamp(0, 50);

  /// Перенести даты можно у подтверждённой брони до дня заезда.
  bool canReschedule(DateTime today) => status == BookingStatus.confirmed && checkIn.isAfter(today);

  bool isUpcoming(DateTime today) => status != BookingStatus.cancelled && checkOut.isAfter(today);

  /// Отмена возможна до дня заезда (правило Booking Service).
  bool canCancel(DateTime today) => status != BookingStatus.cancelled && checkIn.isAfter(today);

  /// Последний день, когда отмена ещё возможна.
  DateTime get freeCancelUntil => cancelUntil ?? checkIn.subtract(const Duration(days: 1));

  /// Дней до заезда (0 — сегодня, отрицательное — уже заехали).
  int daysUntilCheckIn(DateTime today) => checkIn.difference(today).inDays;
}

/// Отели из поисковой выдачи: строки поиска сгруппированы по hotel_id.
class HotelGroup {
  HotelGroup(this.hotelId, this.hotelName, this.city);

  final int hotelId;
  final String hotelName;
  final String city;
  final List<Room> rooms = [];

  Room get cheapest => rooms.reduce((a, b) => a.pricePerNight <= b.pricePerNight ? a : b);
  int get freeRooms => rooms.fold(0, (sum, r) => sum + r.availableRooms);

  static List<HotelGroup> fromRooms(Iterable<Room> rooms) {
    final map = <int, HotelGroup>{};
    for (final room in rooms) {
      map.putIfAbsent(room.hotelId, () => HotelGroup(room.hotelId, room.hotelName, room.city)).rooms.add(room);
    }
    return map.values.toList();
  }
}

/// Сводка для администратора (GET /bookings/stats).
class BookingStats {
  const BookingStats({
    required this.total,
    required this.confirmed,
    required this.cancelled,
    required this.upcoming,
    required this.nights,
    required this.cancelRate,
    required this.revenue,
    required this.topHotels,
    required this.lastDays,
    required this.cancelReasons,
  });

  factory BookingStats.fromJson(Map<String, dynamic> json) => BookingStats(
    total: json['total'] as int,
    confirmed: json['confirmed'] as int,
    cancelled: json['cancelled'] as int,
    upcoming: json['upcoming'] as int,
    nights: json['nights'] as int,
    cancelRate: _toDouble(json['cancel_rate']),
    revenue: [
      for (final r in json['revenue'] as List) (currency: r['currency'] as String, amount: _toDouble(r['amount'])),
    ],
    topHotels: [
      for (final h in json['top_hotels'] as List)
        (
          name: h['hotel_name'] as String? ?? tr('Отель #{0}', [h['hotel_id']]),
          bookings: h['bookings'] as int,
          nights: h['nights'] as int,
        ),
    ],
    lastDays: [
      for (final d in json['last_30_days'] as List)
        (day: _date(d['day']), bookings: d['bookings'] as int, cancelled: d['cancelled'] as int),
    ],
    cancelReasons: [
      for (final r in json['cancel_reasons'] as List) (reason: r['reason'] as String, count: r['count'] as int),
    ],
  );

  final int total;
  final int confirmed;
  final int cancelled;
  final int upcoming;
  final int nights;
  final double cancelRate;
  final List<({String currency, double amount})> revenue;
  final List<({String name, int bookings, int nights})> topHotels;
  final List<({DateTime day, int bookings, int cancelled})> lastDays;
  final List<({String reason, int count})> cancelReasons;
}

/// Промокод (админка). [isPublic] — галочка «Показать всем».
class PromoCode {
  const PromoCode({
    required this.id,
    required this.code,
    required this.percent,
    required this.isPublic,
    required this.active,
    required this.uses,
    this.description,
    this.validUntil,
    this.maxUses,
  });

  factory PromoCode.fromJson(Map<String, dynamic> json) => PromoCode(
    id: json['id'] as int? ?? 0,
    code: json['code'] as String,
    percent: json['percent'] as int,
    description: json['description'] as String?,
    isPublic: json['is_public'] as bool? ?? true,
    active: json['active'] as bool? ?? true,
    validUntil: json['valid_until'] == null ? null : _date(json['valid_until']),
    maxUses: json['max_uses'] as int?,
    uses: json['uses'] as int? ?? 0,
  );

  final int id;
  final String code;
  final int percent;
  final String? description;
  final bool isPublic;
  final bool active;
  final DateTime? validUntil;
  final int? maxUses;
  final int uses;

  bool get exhausted => maxUses != null && uses >= maxUses!;
}

class LoyaltyLevel {
  const LoyaltyLevel({required this.code, required this.name, required this.minPoints, required this.discountPercent});

  factory LoyaltyLevel.fromJson(Map<String, dynamic> json) => LoyaltyLevel(
    code: json['code'] as String,
    // Название уровня приходит по-русски — переводим.
    name: tr(json['name'] as String),
    minPoints: json['min_points'] as int,
    discountPercent: json['discount_percent'] as int,
  );

  final String code;
  final String name;
  final int minPoints;
  final int discountPercent;
}

/// Бонусы за поездки: баллы и уровень (скидка на все брони).
class Loyalty {
  const Loyalty({
    required this.points,
    required this.trips,
    required this.nights,
    required this.level,
    required this.nextLevel,
    required this.pointsToNext,
    required this.levels,
  });

  factory Loyalty.fromJson(Map<String, dynamic> json) => Loyalty(
    points: json['points'] as int,
    trips: json['trips'] as int,
    nights: json['nights'] as int,
    level: LoyaltyLevel.fromJson(json['level'] as Map<String, dynamic>),
    nextLevel: json['next_level'] == null ? null : LoyaltyLevel.fromJson(json['next_level'] as Map<String, dynamic>),
    pointsToNext: json['points_to_next'] as int,
    levels: [for (final l in json['levels'] as List) LoyaltyLevel.fromJson(l as Map<String, dynamic>)],
  );

  final int points;
  final int trips;
  final int nights;
  final LoyaltyLevel level;
  final LoyaltyLevel? nextLevel;
  final int pointsToNext;
  final List<LoyaltyLevel> levels;

  /// Прогресс до следующего уровня, 0..1.
  double get progress => nextLevel == null
      ? 1
      : ((points - level.minPoints) / (nextLevel!.minPoints - level.minPoints)).clamp(0, 1).toDouble();
}

class WaitlistEntry {
  const WaitlistEntry({
    required this.id,
    required this.roomId,
    required this.checkIn,
    required this.checkOut,
    required this.notified,
    this.hotelId,
    this.hotelName,
    this.roomType,
  });

  factory WaitlistEntry.fromJson(Map<String, dynamic> json) => WaitlistEntry(
    id: json['id'] as int,
    roomId: json['room_id'] as int,
    hotelId: json['hotel_id'] as int?,
    hotelName: json['hotel_name'] as String?,
    roomType: json['room_type'] as String?,
    checkIn: _date(json['check_in']),
    checkOut: _date(json['check_out']),
    notified: json['status'] == 'notified',
  );

  final int id;
  final int roomId;
  final int? hotelId;
  final String? hotelName;
  final String? roomType;
  final DateTime checkIn;
  final DateTime checkOut;

  /// Номер освободился, письмо отправлено.
  final bool notified;
}

/// Переписка гостя с отелем. [isGuest] — я гость (иначе персонал отеля).
class ChatThread {
  const ChatThread({
    required this.id,
    required this.hotelId,
    required this.hotelName,
    required this.guestName,
    required this.unread,
    required this.isGuest,
    required this.createdAt,
    this.lastMessage,
    this.lastMessageAt,
  });

  factory ChatThread.fromJson(Map<String, dynamic> json) => ChatThread(
    id: json['id'] as int,
    hotelId: json['hotel_id'] as int,
    hotelName: json['hotel_name'] as String,
    guestName: json['guest_name'] as String,
    unread: json['unread'] as int? ?? 0,
    isGuest: json['me'] == 'guest',
    createdAt: _date(json['created_at']).toLocal(),
    lastMessage: json['last_message'] as String?,
    lastMessageAt: json['last_message_at'] == null ? null : _date(json['last_message_at']).toLocal(),
  );

  final int id;
  final int hotelId;
  final String hotelName;
  final String guestName;
  final int unread;
  final bool isGuest;
  final DateTime createdAt;
  final String? lastMessage;
  final DateTime? lastMessageAt;

  /// Собеседник: для гостя — отель, для персонала — гость.
  String get partner => isGuest ? hotelName : guestName;
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.threadId,
    required this.fromGuest,
    required this.text,
    required this.createdAt,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
    id: json['id'] as int,
    threadId: json['thread_id'] as int,
    fromGuest: json['sender_role'] == 'guest',
    text: json['text'] as String,
    createdAt: _date(json['created_at']).toLocal(),
  );

  final int id;
  final int threadId;
  final bool fromGuest;
  final String text;
  final DateTime createdAt;
}
