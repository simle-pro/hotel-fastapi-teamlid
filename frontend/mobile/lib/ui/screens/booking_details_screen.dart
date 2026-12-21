import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/adaptive.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../widgets/cancel_booking.dart';
import '../widgets/common.dart';
import 'hotel_screen.dart';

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
                    text: 'через $days ${plural(days, 'день', 'дня', 'дней')}',
                    icon: Icons.flight_takeoff_rounded,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(b.hotelName ?? 'Номер #${b.roomId}', style: Theme.of(context).textTheme.headlineMedium),
        const SizedBox(height: 4),
        Text(
          '${roomTypeLabel(b.roomType)} · бронь №${b.id}',
          style: TextStyle(color: palette.textSecondary, fontSize: 15),
        ),
        const SizedBox(height: 16),
        _Card(
          child: Row(
            children: [
              Expanded(
                child: _DateBlock(label: 'Заезд', date: b.checkIn),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: palette.surface, borderRadius: BorderRadius.circular(999)),
                child: Text(nightsLabel(b.nights), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              ),
              Expanded(
                child: _DateBlock(label: 'Выезд', date: b.checkOut, alignEnd: true),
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
              Text('Стоимость', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 10),
              if (b.pricePerNight != null)
                _Row(
                  label: '${money(b.pricePerNight!, b.currency)} × ${nightsLabel(b.nights)}',
                  value: money(b.totalPrice, b.currency),
                ),
              _Row(label: 'Забронировано', value: longDate(b.createdAt.toLocal())),
              const Divider(height: 20),
              _Row(label: 'Итого', value: money(b.totalPrice, b.currency), strong: true),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _CancelInfo(booking: b, now: now),
        const SizedBox(height: 16),
        if (b.hotelId != null)
          OutlinedButton.icon(
            onPressed: () =>
                Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => HotelScreen(hotelId: b.hotelId!))),
            icon: const Icon(Icons.apartment_rounded),
            label: const Text('Открыть отель'),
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
            label: const Text('Отменить бронь'),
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
        appBar: AppBar(title: const Text('Бронь')),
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
        'Бронь отменена',
        [
          if (b.cancelledAt != null) DateFormat('d MMMM, HH:mm', 'ru').format(b.cancelledAt!),
          if (b.cancelReason != null) 'Причина: ${b.cancelReason}',
          'Номер возвращён в продажу',
        ].join('\n'),
      ),
      _ when b.canCancel(now) => (
        Icons.verified_outlined,
        AppColors.green,
        'Бесплатная отмена',
        'До ${dayMonth(b.freeCancelUntil)} включительно. Номер вернётся в продажу, письмо придёт на почту.',
      ),
      _ => (
        Icons.lock_clock_outlined,
        palette.textSecondary,
        'Отмена недоступна',
        'Отменить бронь можно только до дня заезда.',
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
      Text(DateFormat('EEEE', 'ru').format(date), style: TextStyle(color: context.palette.textSecondary, fontSize: 13)),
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
