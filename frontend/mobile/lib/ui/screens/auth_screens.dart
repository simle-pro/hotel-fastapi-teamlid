import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/api_client.dart';
import '../../state/app_scope.dart';
import '../widgets/common.dart';

import 'package:hotel_booking/l10n/l10n.dart';

final _emailRe = RegExp(r'^\S+@\S+\.\S+$');
final _phoneRe = RegExp(r'^\+\d{7,15}$');

String? _validateEmail(String? v) => _emailRe.hasMatch(v?.trim() ?? '') ? null : tr('Введите email');
// Вход: email пользователя или логин администратора (например, use1).
String? _validateLogin(String? v) => (v?.trim().isNotEmpty ?? false) ? null : tr('Введите email или логин');
String? _validatePhone(String? v) =>
    (v == null || v.isEmpty || _phoneRe.hasMatch(v)) ? null : tr('Формат: +992900000000');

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
              Text(tr('Вход'), style: Theme.of(context).textTheme.headlineLarge),
              const SizedBox(height: 6),
              Text(
                tr('Чтобы бронировать и смотреть свои поездки'),
                style: TextStyle(color: context.palette.textSecondary, fontSize: 16),
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.username],
                decoration: InputDecoration(hintText: tr('Email или логин')),
                validator: _validateLogin,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                obscureText: true,
                autofillHints: const [AutofillHints.password],
                decoration: InputDecoration(hintText: tr('Пароль')),
                validator: (v) => (v?.isEmpty ?? true) ? tr('Введите пароль') : null,
                onFieldSubmitted: (_) => _submit(),
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: () => Navigator.of(context)
                      .push<void>(MaterialPageRoute(builder: (_) => ForgotPasswordScreen(email: _email.text.trim()))),
                  child: Text(tr('Забыли пароль?')),
                ),
              ),
              if (_error != null) ...[
                Text(_error!, style: const TextStyle(color: AppColors.red)),
                const SizedBox(height: 12),
              ],
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _loading ? null : _submit,
                child: _loading
                    ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
                    : Text(tr('Войти')),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () async {
                  final ok = await Navigator.of(context)
                      .push<bool>(MaterialPageRoute(builder: (_) => const RegisterScreen()));
                  if (ok == true && context.mounted) Navigator.pop(context, true);
                },
                child: Text(tr('Нет аккаунта? Зарегистрироваться')),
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
        _asManager ? tr('Аккаунт создан. Заявка менеджера отправлена администратору') : tr('Аккаунт создан'),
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
              Text(tr('Регистрация'), style: Theme.of(context).textTheme.headlineLarge),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _firstName,
                      decoration: InputDecoration(hintText: tr('Имя')),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _lastName,
                      decoration: InputDecoration(hintText: tr('Фамилия')),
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
                decoration: InputDecoration(hintText: tr('Телефон, например +992900000000')),
                validator: _validatePhone,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                obscureText: true,
                decoration: InputDecoration(hintText: tr('Пароль, от 8 символов')),
                validator: (v) => (v != null && v.length >= 8 && v.length <= 72) ? null : tr('От 8 до 72 символов'),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                key: const Key('as-manager'),
                value: _asManager,
                onChanged: (v) => setState(() => _asManager = v ?? false),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: Text(tr('Я менеджер — хочу размещать свои отели')),
                subtitle: Text(tr('Администратор рассмотрит заявку')),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _loading ? null : _submit,
                child: _loading
                    ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
                    : Text(tr('Создать аккаунт')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String? validateNewPassword(String? v) =>
    (v != null && v.length >= 8 && v.length <= 72) ? null : tr('От 8 до 72 символов');

/// Поле для 6-значного кода из письма.
class CodeField extends StatelessWidget {
  const CodeField({super.key, required this.controller, this.onCompleted});

  final TextEditingController controller;
  final ValueChanged<String>? onCompleted;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: TextInputType.number,
      autofillHints: const [AutofillHints.oneTimeCode],
      maxLength: 6,
      textAlign: TextAlign.center,
      style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, letterSpacing: 10),
      decoration: const InputDecoration(hintText: '••••••', counterText: ''),
      validator: (v) => RegExp(r'^\d{6}$').hasMatch(v ?? '') ? null : tr('6 цифр из письма'),
      onChanged: (v) {
        if (v.length == 6) onCompleted?.call(v);
      },
    );
  }
}

/// Восстановление пароля: email → код из письма + новый пароль.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key, this.email = ''});

  final String email;

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  late final _email = TextEditingController(text: _emailRe.hasMatch(widget.email) ? widget.email : '');
  final _code = TextEditingController();
  final _password = TextEditingController();
  bool _codeSent = false;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_email, _code, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await action();
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sendCode() => _run(() async {
    await AppScope.api(context).forgotPassword(_email.text.trim());
    if (!mounted) return;
    setState(() => _codeSent = true);
    showMessage(context, tr('Если аккаунт есть, код уже на почте'));
  });

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (!_codeSent) return _sendCode();
    await _run(() async {
      await AppScope.api(context)
          .resetPassword(email: _email.text.trim(), code: _code.text, newPassword: _password.text);
      if (!mounted) return;
      showMessage(context, tr('Пароль изменён, войдите с новым паролем'));
      Navigator.pop(context);
    });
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
              Text(tr('Восстановление пароля'), style: Theme.of(context).textTheme.headlineLarge),
              const SizedBox(height: 6),
              Text(
                _codeSent
                    ? tr('Код отправлен на {0}. Он действует 15 минут.', [_email.text.trim()])
                    : tr('Пришлём код на почту, указанную при регистрации'),
                style: TextStyle(color: context.palette.textSecondary, fontSize: 16),
              ),
              const SizedBox(height: 24),
              TextFormField(
                controller: _email,
                enabled: !_codeSent,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(hintText: 'Email'),
                validator: _validateEmail,
              ),
              if (_codeSent) ...[
                const SizedBox(height: 12),
                CodeField(controller: _code),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _password,
                  obscureText: true,
                  autofillHints: const [AutofillHints.newPassword],
                  decoration: InputDecoration(hintText: tr('Новый пароль (от 8 символов)')),
                  validator: validateNewPassword,
                  onFieldSubmitted: (_) => _submit(),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: AppColors.red)),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _loading ? null : _submit,
                child: _loading
                    ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
                    : Text(_codeSent ? tr('Сменить пароль') : tr('Получить код')),
              ),
              if (_codeSent)
                TextButton(onPressed: _loading ? null : _sendCode, child: Text(tr('Отправить код ещё раз'))),
            ],
          ),
        ),
      ),
    );
  }
}
