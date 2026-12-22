import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'core/config.dart';
import 'core/theme.dart';
import 'l10n/l10n.dart';
import 'data/api_client.dart';
import 'state/app_scope.dart';
import 'state/auth_controller.dart';
import 'state/theme_controller.dart';
import 'ui/screens/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppConfig.load();
  await initializeDateFormatting('ru');
  await initializeDateFormatting('en');
  final locale = LocaleController();
  await locale.restore();
  final auth = AuthController(ApiClient(), chatSocket: true);
  final theme = ThemeController();
  await theme.restore();
  runApp(HotelBookingApp(auth: auth, theme: theme, locale: locale));
  await auth.restore();
}

class HotelBookingApp extends StatelessWidget {
  HotelBookingApp({super.key, required this.auth, ThemeController? theme, LocaleController? locale})
    : theme = theme ?? ThemeController(),
      locale = locale ?? LocaleController();

  final AuthController auth;
  final ThemeController theme;
  final LocaleController locale;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      auth: auth,
      child: ThemeScope(
        controller: theme,
        child: LocaleScope(
          controller: locale,
          child: ListenableBuilder(
            listenable: Listenable.merge([theme, locale]),
            builder: (context, _) => MaterialApp(
              // Смена языка пересоздаёт приложение, чтобы все строки перевелись.
              key: ValueKey(locale.lang),
              title: tr('Отели'),
              debugShowCheckedModeBanner: false,
              theme: buildTheme(),
              darkTheme: buildTheme(Brightness.dark),
              themeMode: theme.mode,
              locale: Locale(locale.lang.intlLocale),
              supportedLocales: const [Locale('ru'), Locale('en')],
              localizationsDelegates: GlobalMaterialLocalizations.delegates,
              home: const AppShell(),
            ),
          ),
        ),
      ),
    );
  }
}
