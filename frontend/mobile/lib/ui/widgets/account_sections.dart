import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/api_client.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../screens/auth_screens.dart';
import '../screens/hotel_screen.dart';
import 'common.dart';

import 'package:hotel_booking/l10n/l10n.dart';

/// Серая карточка раздела профиля с иконкой и заголовком.
class SectionCard extends StatelessWidget {
  const SectionCard({super.key, required this.icon, required this.title, required this.child, this.color});

  final IconData icon;
  final String title;
  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(color: color ?? context.palette.gray, borderRadius: BorderRadius.circular(28)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, size: 22, color: AppColors.onYellow),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(color: color == null ? null : AppColors.onYellow),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );
}

// ---------- Подтверждение email ----------

/// Жёлтая плашка, пока email не подтверждён: получить код и ввести его.
class VerifyEmailCard extends StatefulWidget {
  const VerifyEmailCard({super.key, required this.user});

  final User user;

  @override
  State<VerifyEmailCard> createState() => _VerifyEmailCardState();
}

class _VerifyEmailCardState extends State<VerifyEmailCard> {
  final _code = TextEditingController();
  bool _sent = false;
  bool _busy = false;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    try {
      await AppScope.api(context).sendVerification();
      if (!mounted) return;
      setState(() => _sent = true);
      showMessage(context, tr('Код отправлен на {0}', [widget.user.email]));
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _verify(String code) async {
    setState(() => _busy = true);
    try {
      await AppScope.read(context).verifyEmail(code);
      if (mounted) showMessage(context, tr('Email подтверждён'));
    } catch (e) {
      _code.clear();
      if (mounted) showMessage(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      icon: Icons.mark_email_unread_outlined,
      title: tr('Подтвердите email'),
      color: context.palette.yellowSoft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _sent
                ? tr('Введите 6 цифр из письма. Код действует 15 минут.')
                : tr('На почту придут письма о бронях и отменах — убедитесь, что она ваша.'),
            style: const TextStyle(color: AppColors.onYellow, fontSize: 15),
          ),
          const SizedBox(height: 12),
          if (_sent) ...[
            CodeField(controller: _code, onCompleted: _verify),
            TextButton(onPressed: _busy ? null : _send, child: Text(tr('Отправить ещё раз'))),
          ] else
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton(
                onPressed: _busy ? null : _send,
                style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                child: Text(tr('Получить код')),
              ),
            ),
        ],
      ),
    );
  }
}

// ---------- Безопасность ----------

/// Смена пароля и удаление аккаунта.
class SecurityCard extends StatelessWidget {
  const SecurityCard({super.key, required this.user});

  final User user;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SectionCard(
      icon: Icons.shield_outlined,
      title: tr('Безопасность'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                user.emailVerified ? Icons.verified_rounded : Icons.error_outline_rounded,
                size: 18,
                color: user.emailVerified ? AppColors.green : palette.textSecondary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  user.emailVerified ? tr('Email подтверждён') : tr('Email не подтверждён'),
                  style: TextStyle(color: palette.textSecondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              showDragHandle: true,
              builder: (_) => const _ChangePasswordSheet(),
            ),
            icon: const Icon(Icons.key_rounded),
            label: Text(tr('Сменить пароль')),
          ),
          if (!user.isAdmin) ...[
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                showDragHandle: true,
                builder: (_) => const _DeleteAccountSheet(),
              ),
              style: TextButton.styleFrom(foregroundColor: AppColors.red),
              icon: const Icon(Icons.delete_outline_rounded),
              label: Text(tr('Удалить аккаунт')),
            ),
          ],
        ],
      ),
    );
  }
}

/// Нижняя шторка с полями: учитывает клавиатуру и ограничивает ширину на широком экране.
class _Sheet extends StatelessWidget {
  const _Sheet({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
    child: Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 16),
              ...children,
            ],
          ),
        ),
      ),
    ),
  );
}

class _ChangePasswordSheet extends StatefulWidget {
  const _ChangePasswordSheet();

  @override
  State<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends State<_ChangePasswordSheet> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _current.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppScope.read(context).changePassword(_current.text, _password.text);
      if (!mounted) return;
      Navigator.pop(context);
      showMessage(context, tr('Пароль изменён'));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: _Sheet(
      title: tr('Смена пароля'),
      children: [
        TextFormField(
          controller: _current,
          obscureText: true,
          autofillHints: const [AutofillHints.password],
          decoration: InputDecoration(hintText: tr('Текущий пароль')),
          validator: (v) => (v?.isEmpty ?? true) ? tr('Введите текущий пароль') : null,
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _password,
          obscureText: true,
          autofillHints: const [AutofillHints.newPassword],
          decoration: InputDecoration(hintText: tr('Новый пароль (от 8 символов)')),
          validator: validateNewPassword,
          onFieldSubmitted: (_) => _submit(),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: const TextStyle(color: AppColors.red)),
        ],
        const SizedBox(height: 20),
        FilledButton(onPressed: _busy ? null : _submit, child: Text(tr('Сменить пароль'))),
      ],
    ),
  );
}

class _DeleteAccountSheet extends StatefulWidget {
  const _DeleteAccountSheet();

  @override
  State<_DeleteAccountSheet> createState() => _DeleteAccountSheetState();
}

class _DeleteAccountSheetState extends State<_DeleteAccountSheet> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final messenger = ScaffoldMessenger.of(context);
    try {
      await AppScope.read(context).deleteAccount(_password.text);
      if (mounted) Navigator.pop(context);
      messenger.showSnackBar(SnackBar(content: Text(tr('Аккаунт удалён'))));
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => _Sheet(
    title: tr('Удалить аккаунт?'),
    children: [
      Text(
        tr('Профиль удалится навсегда. Брони останутся у отелей для отчётности, но войти в аккаунт будет нельзя.'),
        style: TextStyle(color: context.palette.textSecondary, fontSize: 15),
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _password,
        obscureText: true,
        onChanged: (_) => setState(() => _error = null),
        decoration: InputDecoration(hintText: tr('Пароль для подтверждения'), errorText: _error),
      ),
      const SizedBox(height: 20),
      FilledButton(
        onPressed: _busy || _password.text.isEmpty ? null : _delete,
        style: FilledButton.styleFrom(backgroundColor: AppColors.red, foregroundColor: Colors.white),
        child: Text(tr('Удалить навсегда')),
      ),
      TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Оставить'))),
    ],
  );
}

// ---------- Избранное ----------

/// Горизонтальная лента избранных отелей.
class FavoritesSection extends StatelessWidget {
  const FavoritesSection({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = AppScope.auth(context);
    final palette = context.palette;
    final list = auth.favorites;
    return SectionCard(
      icon: Icons.favorite_border_rounded,
      title: tr('Избранное'),
      child: !auth.favoritesLoaded
          ? SizedBox(
              height: 150,
              child: Center(child: CircularProgressIndicator(color: palette.ink)),
            )
          : list.isEmpty
          ? Text(tr('Нажмите ♡ на карточке отеля — он появится здесь.'), style: TextStyle(color: palette.textSecondary))
          : SizedBox(
              height: 168,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: list.length,
                separatorBuilder: (_, _) => const SizedBox(width: 12),
                itemBuilder: (context, i) => _FavoriteTile(hotel: list[i]),
              ),
            ),
    );
  }
}

class _FavoriteTile extends StatelessWidget {
  const _FavoriteTile({required this.hotel});

  final Hotel hotel;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return SizedBox(
      width: 170,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () =>
            Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => HotelScreen(hotelId: hotel.id))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HotelCover(
              seed: hotel.id,
              photo: hotel.cover,
              height: 108,
              radius: 20,
              child: Positioned(top: 8, right: 8, child: FavoriteHeart(hotelId: hotel.id, size: 32)),
            ),
            const SizedBox(height: 8),
            Text(
              hotel.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
            ),
            Row(
              children: [
                Flexible(
                  child: Text(
                    hotel.city,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: palette.textSecondary, fontSize: 13),
                  ),
                ),
                if (hotel.rating > 0) ...[
                  const SizedBox(width: 6),
                  const Icon(Icons.star_rounded, size: 14, color: Color(0xFFFFB800)),
                  Text(hotel.rating.toStringAsFixed(1), style: TextStyle(color: palette.textSecondary, fontSize: 13)),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
