import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/adaptive.dart';
import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/photo_picker.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../../state/theme_controller.dart';
import '../widgets/account_sections.dart';
import '../widgets/common.dart';
import '../widgets/cancel_booking.dart';
import 'auth_screens.dart';
import 'booking_details_screen.dart';
import '../widgets/brand_hero.dart';
import '../widgets/perks.dart';
import 'admin_screens.dart';
import 'chat_screens.dart';
import 'manage_screens.dart';

import 'package:hotel_booking/l10n/l10n.dart';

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
      appBar: AppBar(title: Text(tr('Профиль'))),
      body: auth.isRestoring
          ? Center(child: CircularProgressIndicator(color: context.palette.ink))
          : user == null
          ? const _Guest()
          : _Profile(key: ValueKey(user.id), user: user, active: active, onOpenBookings: onOpenBookings),
    );
  }
}

/// Шапка профиля как на сайте: серая карточка с жёлтым градиентом сверху
/// и аватаром, который «наезжает» на градиент.
class _ProfileHero extends StatelessWidget {
  const _ProfileHero({required this.avatar, required this.title, this.badge, this.lines = const []});

  final Widget avatar;
  final String title;
  final Widget? badge;
  final List<(IconData, String)> lines;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: palette.gray, borderRadius: BorderRadius.circular(32)),
      child: Stack(
        children: [
          Container(
            height: 104,
            decoration: const BoxDecoration(gradient: BrandHero.gradient),
            child: const Stack(
              children: [
                Positioned(
                  right: 18,
                  top: -8,
                  child: Icon(Icons.flight_takeoff_rounded, size: 112, color: Color(0x73FFFFFF)),
                ),
              ],
            ),
          ),
          // Аватар «наезжает» на градиент: контент начинается выше нижнего края обложки.
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 56, 20, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(color: palette.gray, shape: BoxShape.circle),
                      child: avatar,
                    ),
                    const Spacer(),
                    ?badge,
                  ],
                ),
                const SizedBox(height: 10),
                Text(title, style: Theme.of(context).textTheme.headlineMedium),
                const SizedBox(height: 6),
                for (final (icon, text) in lines)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(
                      children: [
                        Icon(icon, size: 16, color: palette.textSecondary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            text,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: palette.textSecondary, fontSize: 15),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Аватар профиля с кнопкой-камерой: фото из галереи или с камеры, удаление.
class _EditableAvatar extends StatefulWidget {
  const _EditableAvatar({required this.user});

  final User user;

  @override
  State<_EditableAvatar> createState() => _EditableAvatarState();
}

class _EditableAvatarState extends State<_EditableAvatar> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, String done) async {
    setState(() => _busy = true);
    try {
      await action();
      if (mounted) showMessage(context, done);
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pick(PhotoSource source) async {
    final auth = AppScope.read(context);
    final Uint8List? bytes;
    try {
      bytes = await PhotoPicker.instance.pickOne(source: source, maxSide: 600);
    } catch (e) {
      if (mounted) showMessage(context, tr('Не удалось открыть фото: {0}', [e]), error: true);
      return;
    }
    if (bytes == null || !mounted) return;
    await _run(() => auth.setAvatar(bytes!), tr('Фото профиля обновлено'));
  }

  Future<void> _menu() async {
    final hasPhoto = widget.user.avatarUrl != null;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(tr('Выбрать из галереи')),
              onTap: () => Navigator.pop(context, 'gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: Text(tr('Сделать фото')),
              onTap: () => Navigator.pop(context, 'camera'),
            ),
            if (hasPhoto)
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded, color: AppColors.red),
                title: Text(tr('Удалить фото'), style: TextStyle(color: AppColors.red)),
                onTap: () => Navigator.pop(context, 'delete'),
              ),
          ],
        ),
      ),
    );
    if (!mounted) return;
    switch (action) {
      case 'gallery':
        await _pick(PhotoSource.gallery);
      case 'camera':
        await _pick(PhotoSource.camera);
      case 'delete':
        await _run(AppScope.read(context).removeAvatar, tr('Фото профиля удалено'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: tr('Фото профиля. Изменить'),
      child: GestureDetector(
        onTap: _busy ? null : _menu,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            _Avatar(initials: widget.user.initials, photo: widget.user.avatarUrl),
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.onYellow,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 3),
                ),
                child: _busy
                    ? const Padding(
                        padding: EdgeInsets.all(7),
                        child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.yellow),
                      )
                    : const Icon(Icons.photo_camera_rounded, size: 16, color: AppColors.yellow),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Аватар с инициалами: чёрный круг, жёлтые буквы.
class _Avatar extends StatelessWidget {
  const _Avatar({this.initials, this.photo});

  final String? initials;
  final String? photo;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: 44,
    backgroundColor: AppColors.onYellow,
    foregroundImage: photo == null ? null : NetworkImage(AppConfig.mediaUrl(photo!)),
    onForegroundImageError: photo == null ? null : (_, _) {},
    child: initials == null
        ? const Icon(Icons.person_rounded, color: AppColors.yellow, size: 44)
        : Text(
            initials!,
            style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800, color: AppColors.yellow),
          ),
  );
}

/// Список с отступами: на широком экране — две колонки (как сетка на сайте).
class _ProfileLayout extends StatelessWidget {
  const _ProfileLayout({required this.hero, required this.main, required this.side});

  final Widget hero;
  final List<Widget> main;
  final List<Widget> side;

  static Widget _column(List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (var i = 0; i < children.length; i++) ...[if (i > 0) const SizedBox(height: 16), children[i]],
    ],
  );

  @override
  Widget build(BuildContext context) {
    final bottom = (context.isWide ? 24 : 120) + MediaQuery.paddingOf(context).bottom;
    return ListView(
      padding: EdgeInsets.fromLTRB(16, 8, 16, bottom),
      children: [
        Readable(
          maxWidth: 1100,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              hero,
              const SizedBox(height: 16),
              TwoPane(start: _column(main), end: _column(side), gap: 16),
            ],
          ),
        ),
      ],
    );
  }
}

class _Guest extends StatelessWidget {
  const _Guest();

  @override
  Widget build(BuildContext context) {
    return _ProfileLayout(
      hero: _ProfileHero(
        avatar: _Avatar(),
        title: tr('Войдите в аккаунт'),
        lines: [(Icons.event_available_rounded, tr('Чтобы бронировать отели, видеть поездки и отменять брони'))],
      ),
      main: [
        FilledButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<bool>(builder: (_) => const LoginScreen())),
          child: Text(tr('Войти')),
        ),
        OutlinedButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<bool>(builder: (_) => const RegisterScreen())),
          child: Text(tr('Регистрация')),
        ),
      ],
      side: const [LanguagePicker(), ThemePicker(), ServerTile()],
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
    final auth = AppScope.read(context);
    auth.loadFavorites().ignore();
    try {
      final list = await auth.api.bookings();
      if (mounted) setState(() => _bookings = list);
    } catch (_) {
      if (mounted) setState(() => _bookings ??= []);
    }
  }

  Future<void> _cancel(Booking b) async {
    final cancelled = await cancelBookingFlow(context, b);
    if (cancelled != null && mounted) await _load();
  }

  Future<void> _openBooking(Booking b) async {
    final changed = await Navigator.of(context)
        .push<Booking?>(MaterialPageRoute(builder: (_) => BookingDetailsScreen(booking: b)));
    if (changed != null && mounted) await _load();
  }

  void _open(Widget screen) => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final user = AppScope.auth(context).user ?? widget.user;
    final (role, roleBg, roleFg) = switch (user.role) {
      'admin' => (tr('Администратор'), AppColors.onYellow, AppColors.yellow),
      'manager' => (tr('Менеджер'), AppColors.yellow, AppColors.onYellow),
      _ => (tr('Гость'), context.palette.gray2, context.palette.ink),
    };
    return RefreshIndicator(
      color: context.palette.ink,
      onRefresh: _load,
      child: _ProfileLayout(
        hero: _ProfileHero(
          avatar: _EditableAvatar(user: user),
          title: user.displayName,
          badge: StatusBadge(label: role, color: roleBg, textColor: roleFg),
          lines: [
            (Icons.mail_outline_rounded, user.email),
            if (user.phone != null) (Icons.phone_outlined, user.phone!),
          ],
        ),
        main: [
          if (!user.emailVerified) VerifyEmailCard(user: user),
          _Trips(bookings: _bookings, onCancel: _cancel, onOpen: _openBooking),
          const LoyaltyCard(),
          const WaitlistSection(),
          const FavoritesSection(),
          if (!user.isStaff) _ManagerSection(user: user),
          _PersonalData(user: user),
        ],
        side: [
          _Actions(
            children: [
              _ActionTile(
                icon: Icons.event_note_rounded,
                title: tr('Мои брони'),
                text: tr('Все поездки и отмена'),
                onTap: widget.onOpenBookings,
              ),
              if (user.isManager)
                _ActionTile(
                  icon: Icons.apartment_rounded,
                  title: tr('Мои отели'),
                  text: tr('Отели, номера и цены'),
                  onTap: () => _open(const ManageHotelsScreen()),
                ),
              if (user.isAdmin)
                _ActionTile(
                  icon: Icons.dashboard_customize_outlined,
                  title: tr('Панель управления'),
                  text: tr('Заявки, отели, статистика, промокоды'),
                  onTap: () => _open(const AdminScreen()),
                ),
              if (user.isStaff)
                _ActionTile(
                  icon: Icons.chat_bubble_outline_rounded,
                  title: tr('Сообщения гостей'),
                  text: tr('Чат с гостями ваших отелей'),
                  onTap: () => _open(const ChatsScreen()),
                ),
              _ActionTile(
                icon: Icons.logout_rounded,
                title: tr('Выйти'),
                danger: true,
                onTap: () => AppScope.read(context).logout(),
              ),
            ],
          ),
          SecurityCard(user: user),
          const LanguagePicker(),
          const ThemePicker(),
          const ServerTile(),
        ],
      ),
    );
  }
}

/// Карточка со списком действий, как блок «быстрых действий» на сайте.
class _Actions extends StatelessWidget {
  const _Actions({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(6),
    decoration: BoxDecoration(color: context.palette.gray, borderRadius: BorderRadius.circular(28)),
    child: Column(children: children),
  );
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({required this.icon, required this.title, this.text, this.onTap, this.danger = false});

  final IconData icon;
  final String title;
  final String? text;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final fg = danger ? AppColors.red : palette.ink;
    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: danger ? AppColors.red.withValues(alpha: 0.12) : palette.surface,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: fg, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: fg),
                  ),
                  if (text != null)
                    Text(
                      text!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: palette.textSecondary, fontSize: 13),
                    ),
                ],
              ),
            ),
            if (!danger) Icon(Icons.chevron_right_rounded, color: palette.textSecondary),
          ],
        ),
      ),
    );
  }
}

/// Счётчики и ближайшая поездка: обложка, «через N дней», кнопки «Подробнее» и «Отменить».
class _Trips extends StatelessWidget {
  const _Trips({required this.bookings, required this.onCancel, required this.onOpen});

  final List<Booking>? bookings;
  final ValueChanged<Booking> onCancel;
  final ValueChanged<Booking> onOpen;

  Widget _stat(BuildContext context, int value, String label) => Expanded(
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: context.palette.gray, borderRadius: BorderRadius.circular(24)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$value', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, height: 1.1)),
          const SizedBox(height: 4),
          Text(label, style: TextStyle(color: context.palette.textSecondary, fontSize: 13)),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final list = bookings;
    final palette = context.palette;
    if (list == null) {
      return Container(
        height: 220,
        decoration: BoxDecoration(color: palette.gray, borderRadius: BorderRadius.circular(28)),
        child: Center(child: CircularProgressIndicator(color: palette.ink)),
      );
    }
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
            _stat(
              context,
              upcoming.length,
              plural(upcoming.length, tr('поездка впереди'), tr('поездки впереди'), tr('поездок впереди')),
            ),
            const SizedBox(width: 8),
            _stat(context, active.length, plural(active.length, tr('бронь'), tr('брони'), tr('броней'))),
            const SizedBox(width: 8),
            _stat(context, nights, tr('{0} в отелях', [plural(nights, 'ночь', 'ночи', 'ночей')])),
          ],
        ),
        const SizedBox(height: 12),
        if (next == null)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(color: palette.yellowSoft, borderRadius: BorderRadius.circular(28)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('Поездок пока не запланировано'), style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(
                  tr('Найдите отель по городу и датам — бронь появится здесь'),
                  style: TextStyle(color: palette.textSecondary),
                ),
              ],
            ),
          )
        else
          _NextTrip(booking: next, now: now, onOpen: () => onOpen(next), onCancel: () => onCancel(next)),
      ],
    );
  }
}

class _NextTrip extends StatelessWidget {
  const _NextTrip({required this.booking, required this.now, required this.onOpen, required this.onCancel});

  final Booking booking;
  final DateTime now;
  final VoidCallback onOpen;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final palette = context.palette;
    final days = b.daysUntilCheckIn(now);
    return Material(
      color: palette.gray,
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              HotelCover(
                seed: b.hotelId ?? b.roomId,
                height: 120,
                radius: 20,
                child: Positioned(
                  left: 12,
                  top: 12,
                  child: Pill(
                    text: days > 0
                        ? tr('через {0} {1}', [days, plural(days, 'день', 'дня', 'дней')])
                        : tr('вы в поездке'),
                    icon: Icons.flight_takeoff_rounded,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('БЛИЖАЙШАЯ ПОЕЗДКА'),
                      style: TextStyle(color: palette.textSecondary, fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      b.hotelName ?? tr('Номер #{0}', [b.roomId]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      '${dayMonth(b.checkIn)} — ${dayMonth(b.checkOut)} · ${nightsLabel(b.nights)} · ${roomTypeLabel(b.roomType)}',
                      style: TextStyle(color: palette.textSecondary),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            money(b.totalPrice, b.currency),
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                        ),
                        if (b.canCancel(now))
                          TextButton.icon(
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.red,
                              backgroundColor: AppColors.red.withValues(alpha: 0.1),
                              shape: const StadiumBorder(),
                              visualDensity: VisualDensity.compact,
                            ),
                            onPressed: onCancel,
                            icon: const Icon(Icons.event_busy_rounded, size: 18),
                            label: Text(tr('Отменить')),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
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
      if (mounted) showMessage(context, tr('Профиль сохранён'));
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    // Поля на сером фоне карточки — светлее, как на сайте.
    final fieldTheme = Theme.of(context).inputDecorationTheme.copyWith(fillColor: palette.surface);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: palette.gray, borderRadius: BorderRadius.circular(28)),
      child: Theme(
        data: Theme.of(context).copyWith(inputDecorationTheme: fieldTheme),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.manage_accounts_outlined, size: 22),
                  const SizedBox(width: 10),
                  Text(tr('Личные данные'), style: Theme.of(context).textTheme.titleLarge),
                ],
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _firstName,
                decoration: InputDecoration(labelText: tr('Имя')),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _lastName,
                decoration: InputDecoration(labelText: tr('Фамилия')),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: InputDecoration(labelText: tr('Телефон')),
                validator: (v) => (v == null || v.isEmpty || RegExp(r'^\+\d{7,15}$').hasMatch(v))
                    ? null
                    : tr('Формат: +992900000000'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                initialValue: widget.user.email,
                enabled: false,
                decoration: InputDecoration(labelText: 'Email', helperText: tr('Email изменить нельзя')),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.5))
                    : Text(tr('Сохранить')),
              ),
            ],
          ),
        ),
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
        title: Text(tr('Адрес сервера')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(tr('Адрес компьютера с запущенным проектом, например 192.168.1.5:3000')),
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
          TextButton(onPressed: () => Navigator.pop(context, ''), child: Text(tr('По умолчанию'))),
          TextButton(onPressed: () => Navigator.pop(context, controller.text), child: Text(tr('Сохранить'))),
        ],
      ),
    );
    controller.dispose();
    if (value == null) return;
    await AppConfig.setServer(value);
    if (!mounted) return;
    setState(() {});
    showMessage(context, tr('Сервер: {0}', [AppConfig.serverLabel]));
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.palette.gray,
      borderRadius: BorderRadius.circular(20),
      child: ListTile(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        leading: const Icon(Icons.dns_outlined),
        title: Text(tr('Сервер')),
        subtitle: Text(AppConfig.serverLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: const Icon(Icons.edit_outlined),
        onTap: _edit,
      ),
    );
  }
}

/// Роль менеджера для гостя: заявка и её статус (разделы управления — в списке действий).
class _ManagerSection extends StatefulWidget {
  const _ManagerSection({required this.user});

  final User user;

  @override
  State<_ManagerSection> createState() => _ManagerSectionState();
}

class _ManagerSectionState extends State<_ManagerSection> {
  bool _sending = false;

  Future<void> _apply() async {
    setState(() => _sending = true);
    try {
      await AppScope.read(context).requestManager();
      if (mounted) showMessage(context, tr('Заявка отправлена администратору'));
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
      if (mounted && !AppScope.read(context).user!.isManager) showMessage(context, tr('Заявка ещё на рассмотрении'));
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final pending = user.hasPendingRequest;
    if (pending) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: context.palette.yellowSoft, borderRadius: BorderRadius.circular(24)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.schedule_rounded, color: Color(0xFFB88A00)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(tr('Заявка менеджера на рассмотрении'), style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 2),
                  Text(
                    tr('Администратор получил уведомление. После одобрения появится раздел «Мои отели».'),
                    style: TextStyle(color: context.palette.textSecondary),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero, visualDensity: VisualDensity.compact),
                    onPressed: _sending ? null : _check,
                    child: Text(tr('Проверить статус')),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }
    // Промо-карточка в цветах проекта, как на сайте.
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(28)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('Сдаёте отели?'),
            style: const TextStyle(color: AppColors.onYellow, fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            user.managerStatus == 'rejected'
                ? tr('Прошлая заявка отклонена — можно подать снова.')
                : tr('Станьте менеджером и размещайте свои отели.'),
            style: const TextStyle(color: AppColors.onYellowSoft, fontSize: 14),
          ),
          const SizedBox(height: 14),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              shape: const StadiumBorder(),
              backgroundColor: AppColors.onYellow,
              foregroundColor: Colors.white,
            ),
            onPressed: _sending ? null : _apply,
            child: Text(tr('Стать менеджером')),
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
        Text(tr('Тема'), style: Theme.of(context).textTheme.titleMedium),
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
          segments: [
            ButtonSegment(value: ThemeMode.system, label: Text(tr('Авто'))),
            ButtonSegment(value: ThemeMode.light, label: Text(tr('Светлая'))),
            ButtonSegment(value: ThemeMode.dark, label: Text(tr('Тёмная'))),
          ],
          selected: {controller.mode},
          onSelectionChanged: (v) => controller.setMode(v.first),
        ),
      ],
    );
  }
}

/// Язык приложения: русский, таджикский, английский.
class LanguagePicker extends StatelessWidget {
  const LanguagePicker({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = LocaleScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(tr('Язык'), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        SegmentedButton<AppLang>(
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
          segments: [for (final l in AppLang.values) ButtonSegment(value: l, label: Text(l.label))],
          selected: {controller.lang},
          onSelectionChanged: (v) => controller.set(v.first),
        ),
      ],
    );
  }
}
