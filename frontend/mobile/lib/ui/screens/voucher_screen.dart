import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';

/// Ваучер брони для ресепшена — та же информация, что в PDF на сайте,
/// но прямо в приложении и без интернета (данные брони уже загружены).
class VoucherScreen extends StatelessWidget {
  const VoucherScreen({super.key, required this.booking});

  final Booking booking;

  @override
  Widget build(BuildContext context) {
    final b = booking;
    final user = AppScope.auth(context).user;
    final date = DateFormat('d MMMM y, EEEE', 'ru');
    return Scaffold(
      backgroundColor: AppColors.onYellow,
      appBar: AppBar(
        backgroundColor: AppColors.onYellow,
        foregroundColor: Colors.white,
        title: const Text('Ваучер', style: TextStyle(color: Colors.white)),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Верх «билета»: жёлтый, с номером брони.
                  Container(
                    padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
                    decoration: const BoxDecoration(
                      color: AppColors.yellow,
                      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.apartment_rounded, color: AppColors.onYellow),
                            SizedBox(width: 8),
                            Text(
                              'Отели',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: AppColors.onYellow),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Text(
                          b.hotelName ?? 'Номер #${b.roomId}',
                          style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.onYellow),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${roomTypeLabel(b.roomType)} · ${nightsLabel(b.nights)}',
                          style: const TextStyle(fontSize: 15, color: AppColors.onYellow),
                        ),
                      ],
                    ),
                  ),
                  const _Perforation(),
                  // Низ «билета»: белый, детали.
                  Container(
                    padding: const EdgeInsets.fromLTRB(22, 18, 22, 24),
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
                    ),
                    child: DefaultTextStyle.merge(
                      style: const TextStyle(color: AppColors.onYellow),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _Field(label: 'Номер брони', value: '№ ${b.id}', big: true),
                          _Field(label: 'Гость', value: user?.displayName ?? '—'),
                          _Field(label: 'Заезд', value: date.format(b.checkIn)),
                          _Field(label: 'Выезд', value: date.format(b.checkOut)),
                          _Field(label: 'Итого', value: money(b.totalPrice, b.currency)),
                          _Field(label: 'Статус', value: b.status.label),
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF5F4F2),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: const Text(
                              'Покажите ваучер на ресепшене при заселении. PDF-версию можно скачать на сайте в разделе «Мои брони».',
                              style: TextStyle(fontSize: 13, color: Color(0xFF8C8984), height: 1.35),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.value, this.big = false});

  final String label;
  final String value;
  final bool big;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Color(0xFF8C8984)),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(fontSize: big ? 28 : 17, fontWeight: big ? FontWeight.w800 : FontWeight.w600),
        ),
      ],
    ),
  );
}

/// Линия отрыва между частями «билета»: полукруглые вырезы и пунктир.
class _Perforation extends StatelessWidget {
  const _Perforation();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 24,
    child: Stack(
      children: [
        Positioned.fill(
          child: Column(
            children: [
              Expanded(child: Container(color: AppColors.yellow)),
              Expanded(child: Container(color: Colors.white)),
            ],
          ),
        ),
        Positioned.fill(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: LayoutBuilder(
              builder: (_, c) => Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: List.generate(
                  (c.maxWidth / 12).floor(),
                  (_) => Container(width: 6, height: 2, color: const Color(0x33000000)),
                ),
              ),
            ),
          ),
        ),
        const Positioned(left: -12, top: 0, bottom: 0, child: _Notch()),
        const Positioned(right: -12, top: 0, bottom: 0, child: _Notch()),
      ],
    ),
  );
}

class _Notch extends StatelessWidget {
  const _Notch();

  @override
  Widget build(BuildContext context) => Container(
    width: 24,
    decoration: const BoxDecoration(color: AppColors.onYellow, shape: BoxShape.circle),
  );
}
