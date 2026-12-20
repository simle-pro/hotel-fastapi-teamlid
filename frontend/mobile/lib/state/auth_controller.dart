import 'package:flutter/foundation.dart';

import '../data/api_client.dart';
import '../data/models.dart';

/// Состояние входа: текущий пользователь и действия с аккаунтом.
class AuthController extends ChangeNotifier {
  AuthController(this.api) {
    api.onSessionExpired = () {
      _user = null;
      notifyListeners();
    };
  }

  final ApiClient api;

  User? _user;
  bool _restoring = true;

  User? get user => _user;
  bool get isAuthenticated => _user != null;
  bool get isRestoring => _restoring;

  /// Восстановить сессию по сохранённым токенам при запуске.
  Future<void> restore() async {
    try {
      if (await api.tokens.read() != null) _user = await api.me();
    } on ApiException catch (e) {
      if (!e.isNetwork) await api.tokens.write(null);
    } finally {
      _restoring = false;
      notifyListeners();
    }
  }

  Future<void> login(String email, String password) async {
    await api.login(email.trim(), password);
    _user = await api.me();
    notifyListeners();
  }

  Future<void> register({
    required String email,
    required String password,
    String? firstName,
    String? lastName,
    String? phone,
  }) async {
    await api.register(
      email: email.trim(),
      password: password,
      firstName: firstName?.trim(),
      lastName: lastName?.trim(),
      phone: phone?.trim(),
    );
    await login(email, password);
  }

  Future<void> updateProfile({String? firstName, String? lastName, String? phone}) async {
    final current = _user;
    if (current == null) return;
    _user = await api.updateUser(
      current.id,
      firstName: firstName?.trim(),
      lastName: lastName?.trim(),
      phone: phone?.trim(),
    );
    notifyListeners();
  }

  Future<void> logout() async {
    await api.tokens.write(null);
    _user = null;
    notifyListeners();
  }
}
