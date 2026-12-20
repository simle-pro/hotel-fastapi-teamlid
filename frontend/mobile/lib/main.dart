import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';

import 'core/config.dart';
import 'core/theme.dart';
import 'data/api_client.dart';
import 'state/app_scope.dart';
import 'state/auth_controller.dart';
import 'ui/screens/shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await AppConfig.load();
  await initializeDateFormatting('ru');
  final auth = AuthController(ApiClient());
  runApp(HotelBookingApp(auth: auth));
  await auth.restore();
}

class HotelBookingApp extends StatelessWidget {
  const HotelBookingApp({super.key, required this.auth});

  final AuthController auth;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      auth: auth,
      child: MaterialApp(
        title: 'Отели',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        locale: const Locale('ru'),
        supportedLocales: const [Locale('ru'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: const AppShell(),
      ),
    );
  }
}
