import 'package:material_ui/material_ui.dart';
import 'package:hotel_booking/l10n/l10n.dart';

/// Удобства отеля: код (как в Hotel Service) → подпись и иконка.
typedef Amenity = ({String code, String label, IconData icon});

const List<Amenity> amenities = [
  (code: 'wifi', label: 'Wi‑Fi', icon: Icons.wifi_rounded),
  (code: 'parking', label: 'Парковка', icon: Icons.local_parking_rounded),
  (code: 'breakfast', label: 'Завтрак', icon: Icons.free_breakfast_rounded),
  (code: 'pool', label: 'Бассейн', icon: Icons.pool_rounded),
  (code: 'gym', label: 'Спортзал', icon: Icons.fitness_center_rounded),
  (code: 'spa', label: 'Спа', icon: Icons.spa_rounded),
  (code: 'restaurant', label: 'Ресторан', icon: Icons.restaurant_rounded),
  (code: 'ac', label: 'Кондиционер', icon: Icons.ac_unit_rounded),
  (code: 'airport', label: 'Трансфер', icon: Icons.local_airport_rounded),
  (code: 'pets', label: 'С питомцами', icon: Icons.pets_rounded),
];

/// Удобство по коду; подпись уже на текущем языке.
Amenity amenity(String code) {
  final a = amenities.firstWhere(
    (a) => a.code == code,
    orElse: () => (code: code, label: code, icon: Icons.check_rounded),
  );
  return (code: a.code, label: tr(a.label), icon: a.icon);
}

/// Сортировка выдачи (параметр sort в GET /hotels).
const sorts = {
  'default': 'По умолчанию',
  'price_asc': 'Сначала дешевле',
  'price_desc': 'Сначала дороже',
  'rating_desc': 'По рейтингу',
};
