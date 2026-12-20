import 'package:flutter_test/flutter_test.dart';
import 'package:hotel_booking/core/theme.dart';
import 'package:hotel_booking/data/api_client.dart';
import 'package:hotel_booking/main.dart';
import 'package:hotel_booking/state/auth_controller.dart';
import 'package:hotel_booking/state/theme_controller.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_backend.dart';

void main() {
  setUpAll(() => initializeDateFormatting('ru'));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('тёмная тема: тёмный фон, светлый текст, жёлтый акцент сохраняется', () {
    final dark = buildTheme(Brightness.dark);
    final p = dark.extension<AppPalette>()!;
    expect(dark.brightness, Brightness.dark);
    expect(dark.scaffoldBackgroundColor, AppPalette.dark.surface);
    expect(p.ink.computeLuminance(), greaterThan(0.8));
    expect(dark.colorScheme.primary, AppColors.yellow);
  });

  test('выбор темы запоминается', () async {
    final c = ThemeController();
    await c.setMode(ThemeMode.dark);
    final restored = ThemeController();
    await restored.restore();
    expect(restored.mode, ThemeMode.dark);
  });

  testWidgets('переключение в профиле меняет тему приложения', (tester) async {
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final backend = FakeBackend((_) async => const FakeResponse(<Object>[]));
    final auth = AuthController(ApiClient(dio: backend.dio));
    await tester.pumpWidget(HotelBookingApp(auth: auth));
    await auth.restore();
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Профиль'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Тёмная'));
    await tester.pumpAndSettle();

    final context = tester.element(find.text('Тема'));
    expect(Theme.of(context).brightness, Brightness.dark);
    expect((await SharedPreferences.getInstance()).getString('hb.themeMode'), 'dark');
  });
}
