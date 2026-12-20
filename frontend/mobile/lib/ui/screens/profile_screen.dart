import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../../state/theme_controller.dart';
import '../widgets/common.dart';
import 'auth_screens.dart';
import 'manage_screens.dart';

/// Профиль: вошли — карточка пользователя, поездки, роль и настройки; нет — вход или регистрация.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, this.active = false, this.onOpenBookings});

  /// Вкладка открыта — обновляем поездки.
  final bool active;
  final VoidCallback? onOpenBookings;

  @override
  Widget build(BuildContext context) {
    final auth = AppScope.auth(context);
    final user = auth.user;
    return Scaffold(
      appBar: AppBar(title: const Text('Профиль')),
      body: auth.isRestoring
          ? Center(child: CircularProgressIndicator(color: context.palette.ink))
          : user == null
          ? const _Guest()
          : _Profile(key: ValueKey(user.id), user: user, active: active, onOpenBookings: onOpenBookings),
    );
  }
}

/// Жёлтая «обложка» профиля.
class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFFFE14D), Color(0xFFFFB800), Color(0xFFFF9F43)],
        ),
      ),
      child: Stack(
        children: [
          const Positioned(
            right: -10,
            top: -14,
            child: Icon(Icons.flight_takeoff_rounded, size: 110, color: Color(0x55FFFFFF)),
          ),
          child,
        ],
      ),
    );
  }
}

class _Guest extends StatelessWidget {
  const _Guest();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 120 + MediaQuery.paddingOf(context).bottom),
      children: [
        const _HeroCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 30,
                backgroundColor: AppColors.onYellow,
                child: Icon(Icons.person_rounded, color: AppColors.yellow, size: 34),
              ),
              SizedBox(height: 14),
              Text(
                'Войдите в аккаунт',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.onYellow),
              ),
              SizedBox(height: 4),
              Text(
                'Чтобы бронировать отели, видеть поездки и отменять брони',
                style: TextStyle(fontSize: 15, color: AppColors.onYellow),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<bool>(builder: (_) => const LoginScreen())),
          child: const Text('Войти'),
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<bool>(builder: (_) => const RegisterScreen())),
          child: const Text('Регистрация'),
        ),
        const SizedBox(height: 24),
        const ThemePicker(),
        const SizedBox(height: 16),
        const ServerTile(),
      ],
    );
  }
}

class _Profile extends StatefulWidget {
  const _Profile({super.key, required this.user, required this.active, this.onOpenBookings});

  final User user;
  final bool active;
  final VoidCallback? onOpenBookings;

  @override
  State<_Profile> createState() => _ProfileState();
}

class _ProfileState extends State<_Profile> {
  List<Booking>? _bookings;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_bookings == null) _load();
  }

  @override
  void didUpdateWidget(covariant _Profile old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _load();
  }

  Future<void> _load() async {
    try {
      final list = await AppScope.api(context).bookings();
      if (mounted) setState(() => _bookings = list);
    } catch (_) {
      if (mounted) setState(() => _bookings ??= []);
    }
  }

  Future<void> _cancel(Booking b) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Отменить бронь?', style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 8),
              Text(
                '${b.hotelName ?? 'Номер'}, ${dayMonth(b.checkIn)} — ${dayMonth(b.checkOut)}. '
                'Номер вернётся в продажу, письмо об отмене придёт на почту.',
                style: TextStyle(color: context.palette.textSecondary, fontSize: 15),
              ),
              const SizedBox(height: 20),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.red, foregroundColor: Colors.white),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Отменить бронь'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: () => Navigator.pop(context, false), child: const Text('Не отменять')),
            ],
          ),
        ),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await AppScope.api(context).cancelBooking(b.id);
      if (!mounted) return;
      showMessage(context, 'Бронь отменена');
      await _load();
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = AppScope.auth(context).user ?? widget.user;
    final role = switch (user.role) {
      'admin' => 'Администратор',
      'manager' => 'Менеджер',
      _ => 'Гость',
    };
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 120 + MediaQuery.paddingOf(context).bottom),
        children: [
          _HeroCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 32,
                      backgroundColor: AppColors.onYellow,
                      child: Text(
                        user.initials,
                        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: AppColors.yellow),
                      ),
                    ),
                    const Spacer(),
                    StatusBadge(label: role, color: AppColors.onYellow, textColor: AppColors.yellow),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  user.displayName,
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.onYellow),
                ),
                Text(user.email, style: const TextStyle(fontSize: 15, color: AppColors.onYellow)),
                if (user.phone != null)
                  Text(user.phone!, style: const TextStyle(fontSize: 15, color: AppColors.onYellow)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _Trips(bookings: _bookings, onCancel: _cancel, onOpenBookings: widget.onOpenBookings),
          const SizedBox(height: 16),
          _ManagerSection(user: user),
          const SizedBox(height: 24),
          _PersonalData(user: user),
          const SizedBox(height: 24),
          const ThemePicker(),
          const SizedBox(height: 16),
          const ServerTile(),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.red),
            onPressed: () => AppScope.read(context).logout(),
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Выйти'),
          ),
        ],
      ),
    );
  }
}

/// Счётчики и ближайшая поездка с кнопкой отмены.
class _Trips extends StatelessWidget {
  const _Trips({required this.bookings, required this.onCancel, this.onOpenBookings});

  final List<Booking>? bookings;
  final ValueChanged<Booking> onCancel;
  final VoidCallback? onOpenBookings;

  Widget _stat(BuildContext context, int value, String label) => Expanded(
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: context.palette.gray, borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$value', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
          Text(label, style: TextStyle(color: context.palette.textSecondary, fontSize: 13)),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final list = bookings;
    if (list == null) return LinearProgressIndicator(color: context.palette.ink);
    final now = today();
    final active = list.where((b) => b.status != BookingStatus.cancelled).toList();
    final upcoming = active.where((b) => b.isUpcoming(now)).toList()..sort((a, b) => a.checkIn.compareTo(b.checkIn));
    final nights = active.fold(0, (n, b) => n + b.nights);
    final next = upcoming.firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            _stat(context, upcoming.length, plural(upcoming.length, 'поездка', 'поездки', 'поездок')),
            const SizedBox(width: 8),
            _stat(context, active.length, plural(active.length, 'бронь', 'брони', 'броней')),
            const SizedBox(width: 8),
            _stat(context, nights, plural(nights, 'ночь', 'ночи', 'ночей')),
          ],
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: context.palette.gray, borderRadius: BorderRadius.circular(24)),
          child: next == null
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Поездок пока нет', style: Theme.of(context).textTheme.titleMedium),
                    Text(
                      'Найдите отель — бронь появится здесь',
                      style: TextStyle(color: context.palette.textSecondary),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'БЛИЖАЙШАЯ ПОЕЗДКА',
                      style: TextStyle(color: context.palette.textSecondary, fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Text(next.hotelName ?? 'Номер #${next.roomId}', style: Theme.of(context).textTheme.titleLarge),
                    Text(
                      '${dayMonth(next.checkIn)} — ${dayMonth(next.checkOut)} · ${nightsLabel(next.nights)}',
                      style: TextStyle(color: context.palette.textSecondary),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Text(
                          money(next.totalPrice, next.currency),
                          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                        ),
                        const Spacer(),
                        if (next.canCancel(now))
                          TextButton.icon(
                            style: TextButton.styleFrom(foregroundColor: AppColors.red),
                            onPressed: () => onCancel(next),
                            icon: const Icon(Icons.event_busy_rounded, size: 18),
                            label: const Text('Отменить бронь'),
                          ),
                      ],
                    ),
                  ],
                ),
        ),
        if (onOpenBookings != null) TextButton(onPressed: onOpenBookings, child: const Text('Все брони')),
      ],
    );
  }
}

class _PersonalData extends StatefulWidget {
  const _PersonalData({required this.user});

  final User user;

  @override
  State<_PersonalData> createState() => _PersonalDataState();
}

class _PersonalDataState extends State<_PersonalData> {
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
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Личные данные', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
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
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
                : const Text('Сохранить'),
          ),
        ],
      ),
    );
  }
}

/// Адрес сервера: для APK на телефоне — адрес компьютера в той же Wi-Fi сети.
class ServerTile extends StatefulWidget {
  const ServerTile({super.key});

  @override
  State<ServerTile> createState() => _ServerTileState();
}

class _ServerTileState extends State<ServerTile> {
  Future<void> _edit() async {
    final controller = TextEditingController(text: AppConfig.customServer);
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Адрес сервера'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Адрес компьютера с запущенным проектом, например 192.168.1.5:3000'),
            const SizedBox(height: 12),
            TextField(
              key: const Key('server-field'),
              controller: controller,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(hintText: '192.168.1.5:3000'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, ''), child: const Text('По умолчанию')),
          TextButton(onPressed: () => Navigator.pop(context, controller.text), child: const Text('Сохранить')),
        ],
      ),
    );
    controller.dispose();
    if (value == null) return;
    await AppConfig.setServer(value);
    if (!mounted) return;
    setState(() {});
    showMessage(context, 'Сервер: ${AppConfig.serverLabel}');
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.palette.gray,
      borderRadius: BorderRadius.circular(20),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        leading: const Icon(Icons.dns_outlined),
        title: const Text('Сервер'),
        subtitle: Text(AppConfig.serverLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: const Icon(Icons.edit_outlined),
        onTap: _edit,
      ),
    );
  }
}

/// Роль менеджера: заявка, её статус и вход в разделы управления.
class _ManagerSection extends StatefulWidget {
  const _ManagerSection({required this.user});

  final User user;

  @override
  State<_ManagerSection> createState() => _ManagerSectionState();
}

class _ManagerSectionState extends State<_ManagerSection> {
  bool _sending = false;

  void _open(Widget screen) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

  Future<void> _apply() async {
    setState(() => _sending = true);
    try {
      await AppScope.read(context).requestManager();
      if (mounted) showMessage(context, 'Заявка отправлена администратору');
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// Проверить, не одобрил ли админ заявку (роль и токен обновятся).
  Future<void> _check() async {
    try {
      await AppScope.read(context).reload();
      if (mounted && !AppScope.read(context).user!.isManager) showMessage(context, 'Заявка ещё на рассмотрении');
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    if (user.isAdmin) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FilledButton.icon(
            onPressed: () => _open(const ManagerRequestsScreen()),
            icon: const Icon(Icons.how_to_reg_outlined),
            label: const Text('Заявки менеджеров'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => _open(const ManageHotelsScreen()),
            icon: const Icon(Icons.apartment_rounded),
            label: const Text('Все отели'),
          ),
        ],
      );
    }
    if (user.isManager) {
      return FilledButton.icon(
        onPressed: () => _open(const ManageHotelsScreen()),
        icon: const Icon(Icons.apartment_rounded),
        label: const Text('Мои отели'),
      );
    }
    final pending = user.hasPendingRequest;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: context.palette.gray, borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            pending ? 'Заявка менеджера на рассмотрении' : 'Сдаёте отели?',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            pending
                ? 'Администратор получил уведомление. После одобрения появится раздел «Мои отели».'
                : user.managerStatus == 'rejected'
                ? 'Прошлая заявка отклонена. Можно подать её снова.'
                : 'Станьте менеджером: добавляйте свои отели и номера.',
            style: TextStyle(color: context.palette.textSecondary),
          ),
          const SizedBox(height: 10),
          OutlinedButton(
            onPressed: _sending ? null : (pending ? _check : _apply),
            child: Text(pending ? 'Проверить статус' : 'Стать менеджером'),
          ),
        ],
      ),
    );
  }
}

/// Выбор темы: системная, светлая или тёмная.
class ThemePicker extends StatelessWidget {
  const ThemePicker({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = ThemeScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Тема', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        SegmentedButton<ThemeMode>(
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            backgroundColor: context.palette.gray,
            foregroundColor: context.palette.ink,
            selectedBackgroundColor: AppColors.yellow,
            selectedForegroundColor: AppColors.onYellow,
            side: BorderSide.none,
            minimumSize: const Size.fromHeight(48),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          segments: const [
            ButtonSegment(value: ThemeMode.system, label: Text('Авто')),
            ButtonSegment(value: ThemeMode.light, label: Text('Светлая')),
            ButtonSegment(value: ThemeMode.dark, label: Text('Тёмная')),
          ],
          selected: {controller.mode},
          onSelectionChanged: (v) => controller.setMode(v.first),
        ),
      ],
    );
  }
}
