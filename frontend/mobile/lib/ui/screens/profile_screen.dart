import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../widgets/common.dart';
import 'auth_screens.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = AppScope.auth(context);
    final user = auth.user;
    return Scaffold(
      appBar: AppBar(title: const Text('Профиль')),
      body: auth.isRestoring
          ? const Center(child: CircularProgressIndicator(color: AppColors.ink))
          : user == null
          ? MessageView(
              icon: Icons.person_outline_rounded,
              title: 'Вы не вошли',
              text: 'Войдите или создайте аккаунт, чтобы бронировать отели',
              action: Column(
                children: [
                  FilledButton(
                    onPressed: () =>
                        Navigator.of(context).push(MaterialPageRoute<bool>(builder: (_) => const LoginScreen())),
                    child: const Text('Войти'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () =>
                        Navigator.of(context).push(MaterialPageRoute<bool>(builder: (_) => const RegisterScreen())),
                    child: const Text('Регистрация'),
                  ),
                ],
              ),
            )
          : _ProfileForm(key: ValueKey(user.id), user: user),
    );
  }
}

class _ProfileForm extends StatefulWidget {
  const _ProfileForm({super.key, required this.user});

  final User user;

  @override
  State<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<_ProfileForm> {
  final _form = GlobalKey<FormState>();
  late final _firstName = TextEditingController(text: widget.user.firstName);
  late final _lastName = TextEditingController(text: widget.user.lastName);
  late final _phone = TextEditingController(text: widget.user.phone);
  bool _saving = false;

  @override
  void dispose() {
    _firstName.dispose();
    _lastName.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await AppScope.read(context)
          .updateProfile(firstName: _firstName.text, lastName: _lastName.text, phone: _phone.text);
      if (mounted) showMessage(context, 'Профиль сохранён');
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = AppScope.auth(context).user ?? widget.user;
    return Form(
      key: _form,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 34,
                backgroundColor: AppColors.yellow,
                child: Text(
                  user.initials,
                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppColors.ink),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(user.displayName, style: Theme.of(context).textTheme.titleLarge),
                    Text(user.email, style: const TextStyle(color: AppColors.textSecondary)),
                    if (user.isAdmin) ...[
                      const SizedBox(height: 4),
                      const StatusBadge(label: 'admin', color: AppColors.ink),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          TextFormField(
            controller: _firstName,
            decoration: const InputDecoration(labelText: 'Имя'),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _lastName,
            decoration: const InputDecoration(labelText: 'Фамилия'),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(labelText: 'Телефон'),
            validator: (v) =>
                (v == null || v.isEmpty || RegExp(r'^\+\d{7,15}$').hasMatch(v)) ? null : 'Формат: +992900000000',
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
                : const Text('Сохранить'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => AppScope.read(context).logout(),
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Выйти'),
          ),
        ],
      ),
    );
  }
}
