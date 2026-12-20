import 'package:flutter_test/flutter_test.dart';
import 'package:hotel_booking/core/format.dart';
import 'package:hotel_booking/data/models.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('ru'));

  test('Room.fromJson по контракту 4.2', () {
    final r = Room.fromJson({
      'id': 10,
      'hotel_id': 5,
      'hotel_name': 'Hyatt Regency Dushanbe',
      'city': 'Dushanbe',
      'room_type': 'standard',
      'price_per_night': 120.00,
      'currency': 'USD',
      'available_rooms': 4,
    });
    expect(r.pricePerNight, 120);
    expect(r.availableRooms, 4);
  });

  test('Booking.fromJson по контракту 4.3 и правила отмены', () {
    final b = Booking.fromJson({
      'id': 55,
      'user_id': 1,
      'room_id': 10,
      'check_in': '2030-08-01',
      'check_out': '2030-08-04',
      'nights': 3,
      'total_price': 360.0,
      'status': 'confirmed',
      'created_at': '2026-07-13T10:00:00Z',
    });
    expect(b.status, BookingStatus.confirmed);
    expect(b.totalPrice, 360);
    expect(b.canCancel(DateTime(2030, 7, 31)), isTrue);
    expect(b.canCancel(DateTime(2030, 8, 1)), isFalse);
    expect(b.isUpcoming(DateTime(2030, 8, 4)), isFalse);
  });

  test('HotelGroup группирует номера по отелю', () {
    Room room(int id, int hotel, double price, int free) => Room(
      id: id,
      hotelId: hotel,
      hotelName: 'H$hotel',
      city: 'C',
      roomType: 'standard',
      pricePerNight: price,
      currency: 'USD',
      availableRooms: free,
    );
    final groups = HotelGroup.fromRooms([room(1, 1, 100, 2), room(2, 1, 80, 3), room(3, 2, 50, 1)]);
    expect(groups, hasLength(2));
    expect(groups.first.cheapest.id, 2);
    expect(groups.first.freeRooms, 5);
  });

  test('форматирование', () {
    expect(plural(1, 'ночь', 'ночи', 'ночей'), 'ночь');
    expect(nightsLabel(3), '3 ночи');
    expect(nightsLabel(11), '11 ночей');
    expect(nightsLabel(21), '21 ночь');
    expect(money(360, 'USD'), r'360 $');
    expect(money(75.5, 'USD'), contains('75,50'));
    expect(roomTypeLabel('deluxe'), 'Делюкс');
    expect(roomTypeLabel('penthouse'), 'Penthouse');
  });
}
