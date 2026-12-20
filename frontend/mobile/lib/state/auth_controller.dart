import 'dart:convert';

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
      if (await api.tokens.read() != null) await reload();
    } on ApiException catch (e) {
      if (!e.isNetwork) await api.tokens.write(null);
    } finally {
      _restoring = false;
      notifyListeners();
    }
  }

  Future<void> login(String email, String password) async {
    await api.login(email.trim(), password);
    await reload();
  }

  /// Перечитать профиль. Если админ сменил роль (заявка одобрена), а в токене роль
  /// ещё старая — берём новую пару токенов: иначе Hotel Service не пустит в «Мои отели».
  Future<void> reload() async {
    final user = await api.me();
    final token = (await api.tokens.read())?.accessToken;
    if (token != null && tokenRole(token) != user.role) await api.refreshTokens();
    _user = user;
    notifyListeners();
  }

  /// Подать заявку на роль менеджера.
  Future<void> requestManager() async {
    _user = await api.requestManager();
    notifyListeners();
  }

  Future<void> register({
    required String email,
    required String password,
    String? firstName,
    String? lastName,
    String? phone,
    bool asManager = false,
  }) async {
    await api.register(
      email: email.trim(),
      password: password,
      firstName: firstName?.trim(),
      lastName: lastName?.trim(),
      phone: phone?.trim(),
      asManager: asManager,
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

/// Роль из payload JWT (без проверки подписи — только чтобы заметить смену роли).
String? tokenRole(String token) {
  try {
    final parts = token.split('.');
    if (parts.length < 2) return null;
    final payload = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))));
    return payload is Map ? payload['role'] as String? : null;
  } on FormatException {
    return null;
  }
}
