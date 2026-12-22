import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/api_client.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../screens/hotel_screen.dart';
import 'brand_hero.dart';
import 'common.dart';

import 'package:hotel_booking/l10n/l10n.dart';

IconData _levelIcon(String code) => switch (code) {
  'gold' => Icons.workspace_premium_rounded,
  'silver' => Icons.military_tech_rounded,
  _ => Icons.emoji_events_outlined,
};

/// Бонусы за поездки: баллы, уровень, прогресс до следующего и лестница уровней.
class LoyaltyCard extends StatefulWidget {
  const LoyaltyCard({super.key});

  @override
  State<LoyaltyCard> createState() => _LoyaltyCardState();
}

class _LoyaltyCardState extends State<LoyaltyCard> {
  Loyalty? _loyalty;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final loyalty = await AppScope.api(context).loyalty();
      if (mounted) setState(() => _loyalty = loyalty);
    } catch (_) {
      // Без бонусов карточку просто не показываем.
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _loyalty;
    if (d == null) return const SizedBox.shrink();
    final points = plural(d.points, tr('балл'), tr('балла'), tr('баллов'));
    return Semantics(
      container: true,
      label: tr('Бонусы за поездки: уровень {0}, {1} {2}', [d.level.name, d.points, points]),
      child: BrandHero(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr('БОНУСЫ ЗА ПОЕЗДКИ'),
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: BrandHero.muted),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(_levelIcon(d.level.code), size: 26),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              d.level.name,
                              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('${d.points}', style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, height: 1)),
                    Text(points, style: const TextStyle(fontSize: 13, color: BrandHero.muted)),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: d.progress,
                minHeight: 10,
                color: AppColors.onYellow,
                backgroundColor: BrandHero.tile,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              d.nextLevel == null
                  ? tr('У вас максимальный уровень')
                  : tr('До уровня «{0}» — {1} {2}', [
                      d.nextLevel!.name,
                      d.pointsToNext,
                      plural(d.pointsToNext, 'балл', 'балла', 'баллов'),
                    ]),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (d.level.discountPercent > 0)
              Text(
                tr('Ваша скидка {0}% на все брони', [d.level.discountPercent]),
                style: const TextStyle(color: BrandHero.muted),
              ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
              decoration: BoxDecoration(color: BrandHero.tile, borderRadius: BorderRadius.circular(18)),
              child: Row(
                children: [
                  for (final l in d.levels)
                    Expanded(
                      child: Opacity(
                        opacity: d.points >= l.minPoints ? 1 : 0.5,
                        child: Column(
                          children: [
                            Icon(_levelIcon(l.code), size: 22),
                            Text(
                              l.name,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: l.code == d.level.code ? FontWeight.w800 : FontWeight.w600,
                              ),
                            ),
                            Text(
                              '−${l.discountPercent}% · ${l.minPoints}',
                              style: const TextStyle(fontSize: 11, color: BrandHero.muted),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              tr('{0} {1} · {2}. За поездку — 200 баллов, за каждую ночь — ещё 100.', [
                d.trips,
                plural(d.trips, 'поездка', 'поездки', 'поездок'),
                nightsLabel(d.nights),
              ]),
              style: const TextStyle(fontSize: 12, color: BrandHero.muted),
            ),
          ],
        ),
      ),
    );
  }
}

/// Лист ожидания: номера, о которых гость просил сообщить, когда освободятся.
class WaitlistSection extends StatefulWidget {
  const WaitlistSection({super.key});

  @override
  State<WaitlistSection> createState() => _WaitlistSectionState();
}

class _WaitlistSectionState extends State<WaitlistSection> {
  List<WaitlistEntry> _items = const [];
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final items = await AppScope.api(context).waitlist();
      if (mounted) setState(() => _items = items);
    } catch (_) {
      // нет листа ожидания — нет секции
    }
  }

  Future<void> _leave(WaitlistEntry w) async {
    try {
      await AppScope.api(context).leaveWaitlist(w.id);
      await _load();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_items.isEmpty) return const SizedBox.shrink();
    final palette = context.palette;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: palette.gray, borderRadius: BorderRadius.circular(28)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.notifications_active_outlined),
              const SizedBox(width: 8),
              Text(tr('Лист ожидания'), style: Theme.of(context).textTheme.titleLarge),
            ],
          ),
          const SizedBox(height: 10),
          for (final w in _items)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Material(
                color: palette.surface,
                borderRadius: BorderRadius.circular(18),
                child: ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  onTap: w.hotelId == null
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => HotelScreen(
                              hotelId: w.hotelId!,
                              initialDates: DateTimeRange(start: w.checkIn, end: w.checkOut),
                            ),
                          ),
                        ),
                  title: Text(
                    w.hotelName ?? tr('Номер #{0}', [w.roomId]),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text('${roomTypeLabel(w.roomType)} · ${shortDate(w.checkIn)} — ${shortDate(w.checkOut)}'),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StatusBadge(
                        label: w.notified ? tr('Освободился!') : tr('Ждём'),
                        color: w.notified ? AppColors.green : AppColors.yellow,
                        textColor: w.notified ? Colors.white : AppColors.onYellow,
                      ),
                      IconButton(
                        tooltip: tr('Больше не ждать'),
                        onPressed: () => _leave(w),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Промокоды, которые админ отметил «Показать всем». Нажатие копирует код.
class PublicPromos extends StatefulWidget {
  const PublicPromos({super.key});

  @override
  State<PublicPromos> createState() => _PublicPromosState();
}

class _PublicPromosState extends State<PublicPromos> {
  List<PromoCode> _promos = const [];
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final promos = await AppScope.api(context).publicPromos();
      if (mounted) setState(() => _promos = promos);
    } catch (_) {
      // без промокодов — без блока
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_promos.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 84,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _promos.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final p = _promos[i];
          return Semantics(
            button: true,
            label: tr('Скопировать промокод {0}, скидка {1}%', [p.code, p.percent]),
            excludeSemantics: true,
            child: GestureDetector(
              onTap: () {
                unawaited(Clipboard.setData(ClipboardData(text: p.code)));
                showMessage(context, tr('Промокод {0} скопирован — введите его при бронировании', [p.code]));
              },
              child: SizedBox(
                width: 260,
                child: BrandHero(
                  radius: 22,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    children: [
                      Text('−${p.percent}%', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.local_offer_outlined, size: 15),
                                const SizedBox(width: 4),
                                Flexible(
                                  child: Text(
                                    p.code,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w800, fontFamily: 'monospace'),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Icon(Icons.copy_rounded, size: 13, color: BrandHero.muted),
                              ],
                            ),
                            Text(
                              p.description ?? tr('Скидка на бронирование'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, color: BrandHero.muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
