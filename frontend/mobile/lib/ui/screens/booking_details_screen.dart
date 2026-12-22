import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/adaptive.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/api_client.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../widgets/cancel_booking.dart';
import '../widgets/common.dart';
import 'hotel_screen.dart';
import 'voucher_screen.dart';

import 'package:hotel_booking/l10n/l10n.dart';

/// Цвета бейджа статуса брони — одни и те же в списке и в деталях.
(Color, Color) bookingStatusColors(BuildContext context, BookingStatus status) => switch (status) {
  BookingStatus.confirmed => (AppColors.green, Colors.white),
  BookingStatus.pending => (AppColors.yellow, AppColors.onYellow),
  BookingStatus.cancelled => (context.palette.gray2, context.palette.textSecondary),
};

/// Детали брони: даты, цена по ночам, правило отмены, кнопки «Отель» и «Отменить».
/// Возвращает через `Navigator.pop` отменённую бронь, чтобы список обновился.
class BookingDetailsScreen extends StatefulWidget {
  const BookingDetailsScreen({super.key, required this.booking});

  final Booking booking;

  @override
  State<BookingDetailsScreen> createState() => _BookingDetailsScreenState();
}

class _BookingDetailsScreenState extends State<BookingDetailsScreen> {
  late Booking _booking = widget.booking;
  bool _changed = false;

  Future<void> _cancel() async {
    final cancelled = await cancelBookingFlow(context, _booking);
    if (cancelled == null || !mounted) return;
    setState(() {
      _booking = cancelled;
      _changed = true;
    });
  }

  /// Перенос дат: выбрать новые даты → показать новую цену → подтвердить.
  Future<void> _reschedule() async {
    final b = _booking;
    final now = today();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: now.add(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
      initialDateRange: DateTimeRange(start: b.checkIn, end: b.checkOut),
      helpText: tr('Новые даты'),
      saveText: tr('Готово'),
    );
    if (picked == null || !mounted || picked.duration.inDays < 1) return;
    if (picked.start == b.checkIn && picked.end == b.checkOut) return;
    final api = AppScope.api(context);
    try {
      final room = await api.room(b.roomId, picked.start, picked.end);
      if (!mounted) return;
      if (room.availableRooms < 1) {
        showMessage(context, tr('На эти даты свободных номеров нет'), error: true);
        return;
      }
      final nights = picked.duration.inDays;
      final ok = await showModalBottomSheet<bool>(
        context: context,
        showDragHandle: true,
        builder: (_) =>
            _RescheduleConfirm(booking: b, dates: picked, price: room.pricePerNight * nights, currency: room.currency),
      );
      if (ok != true || !mounted) return;
      final updated = await api.rescheduleBooking(b.id, picked.start, picked.end);
      if (!mounted) return;
      setState(() {
        _booking = updated;
        _changed = true;
      });
      showMessage(context, tr('Даты изменены: {0} — {1}', [shortDate(updated.checkIn), shortDate(updated.checkOut)]));
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = _booking;
    final now = today();
    final palette = context.palette;
    final (badge, badgeText) = bookingStatusColors(context, b.status);
    final days = b.daysUntilCheckIn(now);

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HotelCover(
          seed: b.hotelId ?? b.roomId,
          height: 200,
          radius: 28,
          child: Stack(
            children: [
              Positioned(
                top: 14,
                left: 14,
                child: StatusBadge(label: b.status.label, color: badge, textColor: badgeText),
              ),
              if (b.status != BookingStatus.cancelled && days > 0)
                Positioned(
                  bottom: 14,
                  left: 14,
                  child: Pill(
                    text: tr('через {0} {1}', [days, plural(days, 'день', 'дня', 'дней')]),
                    icon: Icons.flight_takeoff_rounded,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(b.hotelName ?? tr('Номер #{0}', [b.roomId]), style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 4),
        Text(
          tr('{0} · бронь №{1}', [roomTypeLabel(b.roomType), b.id]),
          style: TextStyle(color: palette.textSecondary, fontSize: 15),
        ),
        const SizedBox(height: 16),
        _Card(
          child: Row(
            children: [
              Expanded(
                child: _DateBlock(label: tr('Заезд'), date: b.checkIn),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: palette.surface, borderRadius: BorderRadius.circular(999)),
                child: Text(nightsLabel(b.nights), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              ),
              Expanded(
                child: _DateBlock(label: tr('Выезд'), date: b.checkOut, alignEnd: true),
              ),
            ],
          ),
        ),
      ],
    );

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(tr('Стоимость'), style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 10),
              if (b.pricePerNight != null)
                _Row(
                  label: '${money(b.pricePerNight!, b.currency)} × ${nightsLabel(b.nights)}',
                  value: money(b.totalPrice, b.currency),
                ),
              _Row(label: tr('Забронировано'), value: longDate(b.createdAt.toLocal())),
              if (b.rescheduledAt != null && b.status != BookingStatus.cancelled)
                _Row(label: tr('Даты изменены'), value: longDate(b.rescheduledAt!)),
              const Divider(height: 20),
              _Row(label: tr('Итого'), value: money(b.totalPrice, b.currency), strong: true),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _CancelInfo(booking: b, now: now),
        const SizedBox(height: 16),
        if (b.status != BookingStatus.cancelled) ...[
          FilledButton.icon(
            onPressed: () =>
                Navigator.of(context)
                    .push(MaterialPageRoute<void>(fullscreenDialog: true, builder: (_) => VoucherScreen(booking: b))),
            icon: const Icon(Icons.confirmation_number_outlined),
            label: Text(tr('чек для заселения')),
          ),
          const SizedBox(height: 8),
        ],
        if (b.canReschedule(now)) ...[
          OutlinedButton.icon(
            onPressed: _reschedule,
            icon: const Icon(Icons.edit_calendar_rounded),
            label: Text(tr('Изменить даты')),
          ),
          const SizedBox(height: 8),
        ],
        if (b.hotelId != null)
          OutlinedButton.icon(
            onPressed: () =>
                Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => HotelScreen(hotelId: b.hotelId!))),
            icon: const Icon(Icons.apartment_rounded),
            label: Text(tr('Открыть отель')),
          ),
        if (b.canCancel(now)) ...[
          const SizedBox(height: 8),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.red.withValues(alpha: 0.12),
              foregroundColor: AppColors.red,
            ),
            onPressed: _cancel,
            icon: const Icon(Icons.event_busy_rounded),
            label: Text(tr('Отменить бронь')),
          ),
        ],
      ],
    );

    return PopScope<Object?>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(_changed ? _booking : null);
      },
      child: Scaffold(
        appBar: AppBar(title: Text(tr('Бронь'))),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: Readable(
              maxWidth: 980,
              child: TwoPane(start: header, end: details, startFlex: 6, endFlex: 5, gap: 16),
            ),
          ),
        ),
      ),
    );
  }
}

class _CancelInfo extends StatelessWidget {
  const _CancelInfo({required this.booking, required this.now});

  final Booking booking;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final palette = context.palette;
    final (IconData icon, Color color, String title, String text) = switch (b) {
      _ when b.status == BookingStatus.cancelled => (
        Icons.event_busy_rounded,
        palette.textSecondary,
        tr('Бронь отменена'),
        [
          if (b.cancelledAt != null) '${dayMonth(b.cancelledAt!)}, ${DateFormat('HH:mm').format(b.cancelledAt!)}',
          if (b.cancelReason != null) tr('Причина: {0}', [b.cancelReason]),
          tr('Номер возвращён в продажу'),
        ].join('\n'),
      ),
      _ when b.canCancel(now) => (
        Icons.verified_outlined,
        AppColors.green,
        tr('Бесплатная отмена'),
        tr('До {0} включительно. Номер вернётся в продажу, письмо придёт на почту.', [dayMonth(b.freeCancelUntil)]),
      ),
      _ => (
        Icons.lock_clock_outlined,
        palette.textSecondary,
        tr('Отмена недоступна'),
        tr('Отменить бронь можно только до дня заезда.'),
      ),
    };
    return _Card(
      color: b.status == BookingStatus.cancelled || !b.canCancel(now) ? null : AppColors.green.withValues(alpha: 0.12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 2),
                Text(text, style: TextStyle(color: palette.textSecondary, fontSize: 14, height: 1.35)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.child, this.color});

  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(color: color ?? context.palette.gray, borderRadius: BorderRadius.circular(24)),
    child: child,
  );
}

class _DateBlock extends StatelessWidget {
  const _DateBlock({required this.label, required this.date, this.alignEnd = false});

  final String label;
  final DateTime date;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: alignEnd ? CrossAxisAlignment.end : CrossAxisAlignment.start,
    children: [
      Text(label, style: TextStyle(color: context.palette.textSecondary, fontSize: 13)),
      Text(dayMonth(date), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      Text(weekday(date), style: TextStyle(color: context.palette.textSecondary, fontSize: 13)),
    ],
  );
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value, this.strong = false});

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: strong
                ? const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)
                : TextStyle(color: context.palette.textSecondary),
          ),
        ),
        Text(
          value,
          style: TextStyle(fontWeight: strong ? FontWeight.w800 : FontWeight.w600, fontSize: strong ? 18 : 15),
        ),
      ],
    ),
  );
}

class _RescheduleConfirm extends StatelessWidget {
  const _RescheduleConfirm({required this.booking, required this.dates, required this.price, required this.currency});

  final Booking booking;
  final DateTimeRange dates;
  final double price;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final diff = price - booking.totalPrice;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr('Перенести бронь?'), style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 12),
            _Card(
              child: Column(
                children: [
                  _Row(label: tr('Было'), value: '${shortDate(booking.checkIn)} — ${shortDate(booking.checkOut)}'),
                  _Row(label: tr('Станет'), value: '${shortDate(dates.start)} — ${shortDate(dates.end)}', strong: true),
                  const Divider(height: 20),
                  _Row(label: nightsLabel(dates.duration.inDays), value: money(price, currency), strong: true),
                  if (diff.abs() > 0.001)
                    _Row(label: diff > 0 ? tr('Доплата') : tr('Дешевле на'), value: money(diff.abs(), currency)),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              tr(
                'Номер за вами всё время: старые даты освободятся только после переноса. Письмо с новыми датами придёт на почту.',
              ),
              style: TextStyle(color: palette.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('Перенести'))),
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Отмена'))),
          ],
        ),
      ),
    );
  }
}
