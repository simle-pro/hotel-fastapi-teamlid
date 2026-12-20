import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../widgets/common.dart';
import 'auth_screens.dart';

/// Мои брони: предстоящие / все, отмена с возвратом номера.
class BookingsScreen extends StatefulWidget {
  const BookingsScreen({super.key, required this.active, required this.onFindHotel});

  /// Вкладка открыта — обновляем список при каждом переходе на неё.
  final bool active;
  final VoidCallback onFindHotel;

  @override
  State<BookingsScreen> createState() => _BookingsScreenState();
}

class _BookingsScreenState extends State<BookingsScreen> {
  Future<List<Booking>>? _future;
  bool _upcomingOnly = true;
  int? _loadedFor;

  @override
  void didUpdateWidget(covariant BookingsScreen old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _reload();
  }

  void _reload() {
    final auth = AppScope.read(context);
    if (!auth.isAuthenticated) return;
    final next = auth.api.bookings()..ignore();
    setState(() {
      _future = next;
    });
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
      _reload();
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = AppScope.auth(context);
    final user = auth.user;
    if (user == null) {
      _future = null;
      _loadedFor = null;
      return Scaffold(
        appBar: AppBar(title: const Text('Мои брони')),
        body: MessageView(
          icon: Icons.lock_outline_rounded,
          title: 'Войдите в аккаунт',
          text: 'Чтобы видеть и отменять свои брони',
          action: FilledButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<bool>(builder: (_) => const LoginScreen())),
            child: const Text('Войти'),
          ),
        ),
      );
    }
    if (_loadedFor != user.id) {
      _loadedFor = user.id;
      _future = auth.api.bookings();
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Мои брони'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                selectedBackgroundColor: AppColors.yellow,
                side: BorderSide.none,
                backgroundColor: context.palette.gray,
              ),
              segments: const [
                ButtonSegment(value: true, label: Text('Предстоящие')),
                ButtonSegment(value: false, label: Text('Все')),
              ],
              selected: {_upcomingOnly},
              onSelectionChanged: (s) => setState(() => _upcomingOnly = s.first),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: context.palette.ink,
        onRefresh: () async {
          _reload();
          await _future?.catchError((_) => <Booking>[]);
        },
        child: FutureBuilder<List<Booking>>(
          future: _future,
          builder: (context, snap) {
            if (snap.hasError) {
              return ListView(children: [MessageView.error(snap.error!, onRetry: _reload)]);
            }
            if (!snap.hasData) return Center(child: CircularProgressIndicator(color: context.palette.ink));
            final now = today();
            final list = snap.data!.where((b) => !_upcomingOnly || b.isUpcoming(now)).toList();
            if (list.isEmpty) {
              return ListView(
                children: [
                  const SizedBox(height: 48),
                  MessageView(
                    icon: Icons.event_busy_rounded,
                    title: _upcomingOnly ? 'Предстоящих поездок нет' : 'Броней пока нет',
                    text: 'Найдите отель и забронируйте номер — он появится здесь',
                    action: FilledButton(onPressed: widget.onFindHotel, child: const Text('Найти отель')),
                  ),
                ],
              );
            }
            return ListView.separated(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + MediaQuery.paddingOf(context).bottom),
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, i) =>
                  _BookingCard(booking: list[i], onCancel: list[i].canCancel(now) ? () => _cancel(list[i]) : null),
            );
          },
        ),
      ),
    );
  }
}

class _BookingCard extends StatelessWidget {
  const _BookingCard({required this.booking, this.onCancel});

  final Booking booking;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final (color, textColor) = switch (b.status) {
      BookingStatus.confirmed => (AppColors.green, Colors.white),
      BookingStatus.pending => (AppColors.yellow, AppColors.onYellow),
      BookingStatus.cancelled => (context.palette.gray2, context.palette.textSecondary),
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: context.palette.gray, borderRadius: BorderRadius.circular(24)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 84, child: HotelCover(seed: b.hotelId ?? b.roomId, height: 104, radius: 18)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        b.hotelName ?? 'Номер #${b.roomId}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    StatusBadge(label: b.status.label, color: color, textColor: textColor),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  '${roomTypeLabel(b.roomType)} · №${b.id}',
                  style: TextStyle(color: context.palette.textSecondary, fontSize: 13),
                ),
                const SizedBox(height: 4),
                Text('${dayMonth(b.checkIn)} — ${longDate(b.checkOut)}', style: const TextStyle(fontSize: 14)),
                Text(nightsLabel(b.nights), style: TextStyle(color: context.palette.textSecondary, fontSize: 13)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        money(b.totalPrice, b.currency),
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                      ),
                    ),
                    if (onCancel != null)
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.red,
                          backgroundColor: context.palette.surface,
                          visualDensity: VisualDensity.compact,
                          shape: const StadiumBorder(),
                        ),
                        onPressed: onCancel,
                        child: const Text('Отменить'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
