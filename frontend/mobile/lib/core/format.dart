import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

const _currency = {'USD': r'$', 'EUR': '€', 'RUB': '₽', 'TJS': 'сом.'};

String money(num value, [String? currency]) {
  final isInt = value == value.roundToDouble();
  final text = NumberFormat.decimalPatternDigits(locale: 'ru', decimalDigits: isInt ? 0 : 2).format(value);
  final sign = currency == null ? '' : (_currency[currency] ?? currency);
  return sign.isEmpty ? text : '$text $sign';
}

String plural(int n, String one, String few, String many) {
  final m10 = n % 10, m100 = n % 100;
  if (m10 == 1 && m100 != 11) return one;
  if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return few;
  return many;
}

String nightsLabel(int n) => '$n ${plural(n, 'ночь', 'ночи', 'ночей')}';
String roomsLabel(int n) => '$n ${plural(n, 'номер', 'номера', 'номеров')}';

String shortDate(DateTime d) => DateFormat('d MMM', 'ru').format(d).replaceAll('.', '');
String longDate(DateTime d) => DateFormat('d MMMM y', 'ru').format(d);
String dayMonth(DateTime d) => DateFormat('d MMMM', 'ru').format(d);

DateTime today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

const roomTypes = {
  'standard': 'Стандарт',
  'deluxe': 'Делюкс',
  'suite': 'Люкс',
  'family': 'Семейный',
  'single': 'Одноместный',
  'double': 'Двухместный',
};

String roomTypeLabel(String? t) {
  if (t == null || t.isEmpty) return 'Номер';
  return roomTypes[t.toLowerCase()] ?? '${t[0].toUpperCase()}${t.substring(1)}';
}

/// Детерминированная обложка: в API нет фото, поэтому градиент по id отеля.
const _gradients = [
  [Color(0xFFFFE14D), Color(0xFFFF9F43)],
  [Color(0xFF7BD3EA), Color(0xFF4A90E2)],
  [Color(0xFFA1EEBD), Color(0xFF3FB984)],
  [Color(0xFFFFB4C2), Color(0xFFE85D75)],
  [Color(0xFFC3B1E1), Color(0xFF7B61FF)],
  [Color(0xFFFFD6A5), Color(0xFFFF7F50)],
  [Color(0xFFB5E8FF), Color(0xFF2EC4B6)],
];

LinearGradient coverGradient(int seed) => LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: _gradients[seed.abs() % _gradients.length],
);
