import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/api_client.dart';
import '../../state/app_scope.dart';
import '../widgets/common.dart';

final _emailRe = RegExp(r'^\S+@\S+\.\S+$');
final _phoneRe = RegExp(r'^\+\d{7,15}$');

String? _validateEmail(String? v) => _emailRe.hasMatch(v?.trim() ?? '') ? null : 'Введите email';
// Вход: email пользователя или логин администратора (например, use1).
String? _validateLogin(String? v) => (v?.trim().isNotEmpty ?? false) ? null : 'Введите email или логин';
String? _validatePhone(String? v) => (v == null || v.isEmpty || _phoneRe.hasMatch(v)) ? null : 'Формат: +992900000000';

/// Вход. Возвращает `true` через Navigator.pop при успехе.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await AppScope.read(context).login(_email.text, _password.text);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              Text('Вход', style: Theme.of(context).textTheme.headlineLarge),
              const SizedBox(height: 6),
              Text(
                'Чтобы бронировать и смотреть свои поездки',
                style: TextStyle(color: context.palette.textSecondary, fontSize: 16),
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.username],
                decoration: const InputDecoration(hintText: 'Email или логин'),
                validator: _validateLogin,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                decoration: const InputDecoration(hintText: 'Пароль'),
                validator: (v) => (v?.isEmpty ?? true) ? 'Введите пароль' : null,
                onFieldSubmitted: (_) => _submit(),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: AppColors.red)),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _loading ? null : _submit,
                child: _loading
                    ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
                    : const Text('Войти'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () async {
                  final ok = await Navigator.of(context)
                      .push<bool>(MaterialPageRoute(builder: (_) => const RegisterScreen()));
                  if (ok == true && context.mounted) Navigator.pop(context, true);
                },
                child: const Text('Нет аккаунта? Зарегистрироваться'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _firstName = TextEditingController();
  final _lastName = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  bool _loading = false;
  bool _asManager = false;

  @override
  void dispose() {
    for (final c in [_firstName, _lastName, _email, _phone, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await AppScope.read(context).register(
        email: _email.text,
        password: _password.text,
        firstName: _firstName.text,
        lastName: _lastName.text,
        phone: _phone.text,
        asManager: _asManager,
      );
      if (!mounted) return;
      showMessage(
        context,
        _asManager ? 'Аккаунт создан. Заявка менеджера отправлена администратору' : 'Аккаунт создан',
      );
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            children: [
              Text('Регистрация', style: Theme.of(context).textTheme.headlineLarge),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _firstName,
                      decoration: const InputDecoration(hintText: 'Имя'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _lastName,
                      decoration: const InputDecoration(hintText: 'Фамилия'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(hintText: 'Email'),
                validator: _validateEmail,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(hintText: 'Телефон, например +992900000000'),
                validator: _validatePhone,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(hintText: 'Пароль, от 8 символов'),
                validator: (v) => (v != null && v.length >= 8 && v.length <= 72) ? null : 'От 8 до 72 символов',
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                key: const Key('as-manager'),
                value: _asManager,
                onChanged: (v) => setState(() => _asManager = v ?? false),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Я менеджер — хочу размещать свои отели'),
                subtitle: const Text('Администратор рассмотрит заявку'),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _loading ? null : _submit,
                child: _loading
                    ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
                    : const Text('Создать аккаунт'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
