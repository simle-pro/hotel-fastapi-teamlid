import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hotel_booking/l10n/l10n.dart';

const _currency = {'USD': r'$', 'EUR': '€', 'RUB': '₽', 'TJS': 'сом.'};

String money(num value, [String? currency]) {
  final isInt = value == value.roundToDouble();
  final text = NumberFormat.decimalPatternDigits(
    locale: currentLang.intlLocale,
    decimalDigits: isInt ? 0 : 2,
  ).format(value);
  final sign = currency == null ? '' : tr(_currency[currency] ?? currency);
  return sign.isEmpty ? text : '$text $sign';
}

/// Форма слова для числа n (формы передаются по-русски и переводятся).
/// Английский: 1 — one, иначе many; таджикский после числа — всегда one.
String plural(int n, String one, String few, String many) {
  switch (currentLang) {
    case AppLang.en:
      return tr(n == 1 ? one : many);
    case AppLang.tg:
      return tr(one);
    case AppLang.ru:
      final m10 = n % 10, m100 = n % 100;
      if (m10 == 1 && m100 != 11) return one;
      if (m10 >= 2 && m10 <= 4 && (m100 < 12 || m100 > 14)) return few;
      return many;
  }
}

String nightsLabel(int n) => tr('{0} {1}', [n, plural(n, 'ночь', 'ночи', 'ночей')]);
String roomsLabel(int n) => tr('{0} {1}', [n, plural(n, 'номер', 'номера', 'номеров')]);

/// Месяцы по-таджикски: в intl нет таджикского языка.
const _tgMonths = [
  'январ',
  'феврал',
  'март',
  'апрел',
  'май',
  'июн',
  'июл',
  'август',
  'сентябр',
  'октябр',
  'ноябр',
  'декабр',
];

String shortDate(DateTime d) => switch (currentLang) {
  AppLang.tg => '${d.day} ${_tgMonths[d.month - 1].substring(0, 3)}',
  AppLang.en => DateFormat('MMM d', 'en').format(d),
  AppLang.ru => DateFormat('d MMM', 'ru').format(d).replaceAll('.', ''),
};
String longDate(DateTime d) => switch (currentLang) {
  AppLang.tg => '${d.day} ${_tgMonths[d.month - 1]} ${d.year}',
  AppLang.en => DateFormat('MMMM d, y', 'en').format(d),
  AppLang.ru => DateFormat('d MMMM y', 'ru').format(d),
};
const _tgWeekdays = ['душанбе', 'сешанбе', 'чоршанбе', 'панҷшанбе', 'ҷумъа', 'шанбе', 'якшанбе'];

/// День недели: «понедельник», «Monday», «душанбе».
String weekday(DateTime d) => switch (currentLang) {
  AppLang.tg => _tgWeekdays[d.weekday - 1],
  AppLang.en => DateFormat('EEEE', 'en').format(d),
  AppLang.ru => DateFormat('EEEE', 'ru').format(d),
};

String dayMonth(DateTime d) => switch (currentLang) {
  AppLang.tg => '${d.day} ${_tgMonths[d.month - 1]}',
  AppLang.en => DateFormat('MMMM d', 'en').format(d),
  AppLang.ru => DateFormat('d MMMM', 'ru').format(d),
};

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
  if (t == null || t.isEmpty) return tr('Номер');
  return tr(roomTypes[t.toLowerCase()] ?? '${t[0].toUpperCase()}${t.substring(1)}');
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
