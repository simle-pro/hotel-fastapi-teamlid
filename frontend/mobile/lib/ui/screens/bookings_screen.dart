import 'package:material_ui/material_ui.dart';

import '../../core/adaptive.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../widgets/common.dart';
import '../widgets/cancel_booking.dart';
import 'auth_screens.dart';
import 'booking_details_screen.dart';

import 'package:hotel_booking/l10n/l10n.dart';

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
    final cancelled = await cancelBookingFlow(context, b);
    if (cancelled != null && mounted) _reload();
  }

  Future<void> _open(Booking b) async {
    final changed = await Navigator.of(context)
        .push<Booking?>(MaterialPageRoute(builder: (_) => BookingDetailsScreen(booking: b)));
    if (changed != null && mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final auth = AppScope.auth(context);
    final user = auth.user;
    if (user == null) {
      _future = null;
      _loadedFor = null;
      return Scaffold(
        appBar: AppBar(title: Text(tr('Мои брони'))),
        body: MessageView(
          icon: Icons.lock_outline_rounded,
          title: tr('Войдите в аккаунт'),
          text: tr('Чтобы видеть и отменять свои брони'),
          action: FilledButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<bool>(builder: (_) => const LoginScreen())),
            child: Text(tr('Войти')),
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
        title: Text(tr('Мои брони')),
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
              segments: [
                ButtonSegment(value: true, label: Text(tr('Предстоящие'))),
                ButtonSegment(value: false, label: Text(tr('Все'))),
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
                    title: _upcomingOnly ? tr('Предстоящих поездок нет') : tr('Броней пока нет'),
                    text: tr('Найдите отель и забронируйте номер — он появится здесь'),
                    action: FilledButton(onPressed: widget.onFindHotel, child: Text(tr('Найти отель'))),
                  ),
                ],
              );
            }
            // Снизу — место под плавающую панель вкладок (она входит в padding); на широком — две колонки.
            final bottom = 16 + MediaQuery.paddingOf(context).bottom;
            return LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= Breakpoints.bookingColumns ? 2 : 1;
                Widget card(Booking b) => _BookingCard(
                  booking: b,
                  onTap: () => _open(b),
                  onCancel: b.canCancel(now) ? () => _cancel(b) : null,
                );
                if (columns == 1) {
                  return ListView.separated(
                    padding: EdgeInsets.fromLTRB(16, 16, 16, bottom),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, i) => card(list[i]),
                  );
                }
                return ListView.builder(
                  padding: EdgeInsets.fromLTRB(16, 16, 16, bottom),
                  itemCount: (list.length / 2).ceil(),
                  itemBuilder: (context, row) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: card(list[row * 2])),
                          const SizedBox(width: 12),
                          Expanded(
                            child: row * 2 + 1 < list.length ? card(list[row * 2 + 1]) : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

class _BookingCard extends StatelessWidget {
  const _BookingCard({required this.booking, required this.onTap, this.onCancel});

  final Booking booking;
  final VoidCallback onTap;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final palette = context.palette;
    final (color, textColor) = bookingStatusColors(context, b.status);
    final note = switch (b) {
      _ when b.status == BookingStatus.cancelled =>
        b.cancelReason == null ? null : (tr('Причина: {0}', [b.cancelReason]), palette.textSecondary),
      _ when onCancel != null => (tr('Бесплатная отмена до {0}', [dayMonth(b.freeCancelUntil)]), AppColors.green),
      _ => null,
    };
    return Material(
      color: palette.gray,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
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
                            b.hotelName ?? tr('Номер #{0}', [b.roomId]),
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
                      style: TextStyle(color: palette.textSecondary, fontSize: 13),
                    ),
                    const SizedBox(height: 4),
                    Text('${dayMonth(b.checkIn)} — ${longDate(b.checkOut)}', style: const TextStyle(fontSize: 14)),
                    Text(nightsLabel(b.nights), style: TextStyle(color: palette.textSecondary, fontSize: 13)),
                    if (note != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        note.$1,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: note.$2, fontSize: 13, fontWeight: FontWeight.w600),
                      ),
                    ],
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
                              backgroundColor: palette.surface,
                              visualDensity: VisualDensity.compact,
                              shape: const StadiumBorder(),
                            ),
                            onPressed: onCancel,
                            child: Text(tr('Отменить')),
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
