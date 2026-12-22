import 'package:material_ui/material_ui.dart';

import '../../core/adaptive.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../widgets/common.dart';

import 'package:hotel_booking/l10n/l10n.dart';

/// Статистика броней для администратора (данные считает Booking Service).
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  BookingStats? _stats;
  Object? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_stats == null && _error == null) _load();
  }

  Future<void> _load() async {
    try {
      final stats = await AppScope.api(context).bookingStats();
      if (mounted) {
        setState(() {
          _stats = stats;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _stats;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Статистика'))),
      body: _error != null && s == null
          ? MessageView.error(_error!, onRetry: _load)
          : s == null
          ? Center(child: CircularProgressIndicator(color: context.palette.ink))
          : RefreshIndicator(
              color: context.palette.ink,
              onRefresh: _load,
              child: ListView(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 24 + MediaQuery.paddingOf(context).bottom),
                children: [Readable(maxWidth: 900, child: _StatsBody(stats: s))],
              ),
            ),
    );
  }
}

class _StatsBody extends StatelessWidget {
  const _StatsBody({required this.stats});

  final BookingStats stats;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    final revenue = s.revenue.isEmpty ? '—' : s.revenue.map((r) => money(r.amount, r.currency)).join(' · ');
    final tiles = [
      _Tile(value: '${s.total}', label: plural(s.total, tr('бронь всего'), tr('брони всего'), tr('броней всего'))),
      _Tile(value: '${s.upcoming}', label: tr('впереди')),
      _Tile(value: '${(s.cancelRate * 100).round()}%', label: tr('отмен')),
      _Tile(value: '${s.nights}', label: plural(s.nights, tr('ночь продана'), tr('ночи продано'), tr('ночей продано'))),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, c) {
            final perRow = c.maxWidth >= Breakpoints.bookingColumns ? 4 : 2;
            final width = (c.maxWidth - 10 * (perRow - 1)) / perRow;
            return Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [for (final t in tiles) SizedBox(width: width, child: t)],
            );
          },
        ),
        const SizedBox(height: 10),
        _Tile(value: revenue, label: tr('Выручка по подтверждённым броням'), accent: true),
        const SizedBox(height: 16),
        _Days(days: s.lastDays),
        const SizedBox(height: 16),
        TwoPane(
          gap: 16,
          start: _Ranked(
            title: tr('Популярные отели'),
            rows: [
              for (final h in s.topHotels)
                (label: h.name, value: h.bookings, hint: '${h.bookings} · ${nightsLabel(h.nights)}'),
            ],
          ),
          end: _Ranked(
            title: tr('Причины отмен'),
            rows: [for (final r in s.cancelReasons) (label: r.reason, value: r.count, hint: '${r.count}')],
          ),
        ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.value, required this.label, this.accent = false});

  final String value;
  final String label;
  final bool accent;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: accent ? null : context.palette.gray,
      gradient: accent ? AppColors.brandGradient : null,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            height: 1.1,
            color: accent ? AppColors.onYellow : context.palette.ink,
          ),
        ),
        const SizedBox(height: 4),
        Text(label, style: TextStyle(fontSize: 13, color: accent ? AppColors.onYellowSoft : context.palette.textSecondary)),
      ],
    ),
  );
}

/// Столбики за 30 дней: жёлтый — новые брони в этот день, красный — отмены.
class _Days extends StatelessWidget {
  const _Days({required this.days});

  final List<({DateTime day, int bookings, int cancelled})> days;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final max = days.fold(1, (m, d) => [m, d.bookings, d.cancelled].reduce((a, b) => a > b ? a : b));
    Widget bar(int value, Color color) => Expanded(
      child: FractionallySizedBox(
        heightFactor: value / max,
        alignment: Alignment.bottomCenter,
        child: Container(
          decoration: BoxDecoration(
            color: color,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: palette.gray, borderRadius: BorderRadius.circular(28)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(tr('Брони за 30 дней'), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 6),
          Row(
            children: [
              _legend(const Color(0xFFFFC800), tr('новые'), palette),
              const SizedBox(width: 14),
              _legend(AppColors.red, tr('отмены'), palette),
            ],
          ),
          const SizedBox(height: 14),
          Semantics(
            label: tr('Новых броней за 30 дней: {0}, отмен: {1}', [
              days.fold<int>(0, (n, d) => n + d.bookings),
              days.fold<int>(0, (n, d) => n + d.cancelled),
            ]),
            child: SizedBox(
              height: 120,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final d in days)
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 1),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [bar(d.bookings, const Color(0xFFFFC800)), bar(d.cancelled, AppColors.red)],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Divider(height: 1, color: palette.border),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (days.isNotEmpty)
                Text(shortDate(days.first.day), style: TextStyle(color: palette.textSecondary, fontSize: 12)),
              Text(tr('сегодня'), style: TextStyle(color: palette.textSecondary, fontSize: 12)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legend(Color color, String text, AppPalette palette) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
      ),
      const SizedBox(width: 6),
      Text(text, style: TextStyle(color: palette.textSecondary, fontSize: 13)),
    ],
  );
}

class _Ranked extends StatelessWidget {
  const _Ranked({required this.title, required this.rows});

  final String title;
  final List<({String label, int value, String hint})> rows;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final max = rows.fold(1, (m, r) => r.value > m ? r.value : m);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: palette.gray, borderRadius: BorderRadius.circular(28)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 12),
          if (rows.isEmpty) Text(tr('Пока пусто'), style: TextStyle(color: palette.textSecondary)),
          for (final r in rows) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    r.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 8),
                Text(r.hint, style: TextStyle(color: palette.textSecondary, fontSize: 13)),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: LinearProgressIndicator(
                value: r.value / max,
                minHeight: 6,
                color: palette.ink,
                backgroundColor: palette.gray2,
              ),
            ),
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}
