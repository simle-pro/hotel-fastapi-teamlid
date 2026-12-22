import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'core/config.dart';
import 'core/theme.dart';
import 'data/api_client.dart';
import 'state/app_scope.dart';
import 'state/auth_controller.dart';
import 'state/theme_controller.dart';
import 'ui/screens/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppConfig.load();
  await initializeDateFormatting('ru');
  final auth = AuthController(ApiClient(), chatSocket: true);
  final theme = ThemeController();
  await theme.restore();
  runApp(HotelBookingApp(auth: auth, theme: theme));
  await auth.restore();
}

class HotelBookingApp extends StatelessWidget {
  HotelBookingApp({super.key, required this.auth, ThemeController? theme}) : theme = theme ?? ThemeController();

  final AuthController auth;
  final ThemeController theme;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      auth: auth,
      child: ThemeScope(
        controller: theme,
        child: ListenableBuilder(
          listenable: theme,
          builder: (context, _) => MaterialApp(
            title: 'Отели',
            debugShowCheckedModeBanner: false,
            theme: buildTheme(),
            darkTheme: buildTheme(Brightness.dark),
            themeMode: theme.mode,
            locale: const Locale('ru'),
            supportedLocales: const [Locale('ru'), Locale('en')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            home: const AppShell(),
          ),
        ),
      ),
    );
  }
}
