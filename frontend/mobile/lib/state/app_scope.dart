import 'package:material_ui/material_ui.dart';

import '../data/api_client.dart';
import 'auth_controller.dart';

/// Внедрение зависимостей без сторонних пакетов: InheritedNotifier поверх AuthController.
class AppScope extends InheritedNotifier<AuthController> {
  const AppScope({super.key, required AuthController auth, required super.child}) : super(notifier: auth);

  static AuthController auth(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;

  /// Без подписки на изменения (для вызовов из обработчиков).
  static AuthController read(BuildContext context) => context.getInheritedWidgetOfExactType<AppScope>()!.notifier!;

  static ApiClient api(BuildContext context) => read(context).api;
}
