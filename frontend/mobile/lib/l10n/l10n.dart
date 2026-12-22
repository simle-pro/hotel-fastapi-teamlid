import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'translations.dart';

/// Языки приложения: русский (основной, он же ключ перевода), таджикский и английский.
enum AppLang {
  ru('Русский', 'RU'),
  tg('Тоҷикӣ', 'TJ'),
  en('English', 'EN');

  const AppLang(this.label, this.short);

  final String label;
  final String short;

  /// Локаль для DateFormat и виджетов Material. У Flutter и intl нет таджикского —
  /// для них берём русский, а свои строки и названия месяцев переводим сами.
  String get intlLocale => this == AppLang.en ? 'en' : 'ru';
}

AppLang _current = AppLang.ru;

/// Текущий язык (для форматирования дат и чисел).
AppLang get currentLang => _current;

/// Перевод строки. Ключ — русский текст; {0}, {1} — подстановки из [args].
/// Нет перевода — возвращаем русский текст, чтобы экран никогда не был пустым.
String tr(String key, [List<Object?> args = const []]) {
  final text = _current == AppLang.ru ? key : (translations[_current.name]?[key] ?? key);
  if (args.isEmpty) return text;
  return text.replaceAllMapped(RegExp(r'\{(\d+)\}'), (m) {
    final i = int.parse(m.group(1)!);
    return i < args.length ? '${args[i]}' : m.group(0)!;
  });
}

/// Доступ к [LocaleController] из виджетов.
class LocaleScope extends InheritedNotifier<LocaleController> {
  const LocaleScope({super.key, required LocaleController controller, required super.child})
    : super(notifier: controller);

  static LocaleController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LocaleScope>()!.notifier!;
}

/// Выбор языка; сохраняется между запусками.
class LocaleController extends ChangeNotifier {
  static const _key = 'hb.lang';

  AppLang get lang => _current;

  Future<void> restore() async {
    final saved = (await SharedPreferences.getInstance()).getString(_key);
    _current = AppLang.values.firstWhere((l) => l.name == saved, orElse: () => AppLang.ru);
    notifyListeners();
  }

  Future<void> set(AppLang lang) async {
    if (lang == _current) return;
    _current = lang;
    notifyListeners();
    await (await SharedPreferences.getInstance()).setString(_key, lang.name);
  }
}
