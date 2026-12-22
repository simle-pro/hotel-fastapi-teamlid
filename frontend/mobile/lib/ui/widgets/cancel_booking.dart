import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import 'common.dart';

import 'package:hotel_booking/l10n/l10n.dart';

/// Частые причины отмены — выбираются одним касанием, «Другое» открывает поле ввода.
const cancelReasons = ['Изменились планы', 'Нашёл вариант дешевле', 'Ошибся с датами', 'Другое'];

/// Спрашивает подтверждение и причину, отменяет бронь на сервере.
/// Возвращает отменённую бронь или null, если гость передумал или сервер отказал.
Future<Booking?> cancelBookingFlow(BuildContext context, Booking booking) async {
  final reason = await showModalBottomSheet<_CancelAnswer>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => _CancelSheet(booking: booking),
  );
  if (reason == null || !context.mounted) return null;
  try {
    final cancelled = await AppScope.api(context).cancelBooking(booking.id, reason: reason.text);
    if (context.mounted) showMessage(context, tr('Бронь отменена. Письмо придёт на почту'));
    return cancelled;
  } catch (e) {
    if (context.mounted) showMessage(context, errorText(e), error: true);
    return null;
  }
}

/// Ответ окна: подтвердил отмену, с причиной или без.
class _CancelAnswer {
  const _CancelAnswer(this.text);

  final String? text;
}

class _CancelSheet extends StatefulWidget {
  const _CancelSheet({required this.booking});

  final Booking booking;

  @override
  State<_CancelSheet> createState() => _CancelSheetState();
}

class _CancelSheetState extends State<_CancelSheet> {
  String? _reason;
  final _other = TextEditingController();

  @override
  void dispose() {
    _other.dispose();
    super.dispose();
  }

  String? get _reasonText => _reason == tr('Другое') ? _other.text.trim() : _reason;

  @override
  Widget build(BuildContext context) {
    final b = widget.booking;
    final palette = context.palette;
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(tr('Отменить бронь?'), style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 8),
            Text(
              tr('{0}, {1} — {2}. Номер вернётся в продажу, письмо об отмене придёт на почту.', [
                b.hotelName ?? 'Номер',
                dayMonth(b.checkIn),
                dayMonth(b.checkOut),
              ]),
              style: TextStyle(color: palette.textSecondary, fontSize: 15),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.green.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  const Icon(Icons.verified_outlined, color: AppColors.green, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      tr('Отмена бесплатная — до {0} включительно', [dayMonth(b.freeCancelUntil)]),
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Text(tr('Причина (необязательно)'), style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final r in cancelReasons)
                  _ReasonChip(
                    label: tr(r),
                    selected: _reason == r,
                    onTap: () => setState(() => _reason = _reason == r ? null : r),
                  ),
              ],
            ),
            if (_reason == tr('Другое')) ...[
              const SizedBox(height: 12),
              TextField(
                key: const Key('cancel-reason-field'),
                controller: _other,
                autofocus: true,
                maxLength: 255,
                minLines: 2,
                maxLines: 4,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(hintText: tr('Расскажите, что случилось')),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.red, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(context, _CancelAnswer(_reasonText)),
              child: Text(tr('Отменить бронь')),
            ),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: () => Navigator.pop(context), child: Text(tr('Не отменять'))),
          ],
        ),
      ),
    );
  }
}

/// Чип причины: как фильтры на главной, но длинный текст переносится, а не вылезает за край.
class _ReasonChip extends StatelessWidget {
  const _ReasonChip({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? palette.ink : palette.gray,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Text(
              label,
              style: TextStyle(
                color: selected ? palette.onInk : palette.ink,
                fontWeight: FontWeight.w600,
                fontSize: 15,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
