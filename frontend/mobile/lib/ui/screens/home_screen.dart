import 'package:material_ui/material_ui.dart';

import '../../core/adaptive.dart';
import '../../core/amenities.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../widgets/common.dart';
import '../widgets/perks.dart';
import 'hotel_screen.dart';

import 'package:hotel_booking/l10n/l10n.dart';

const _priceFilters = [50, 100, 150, 300];

/// Главная: поиск по городу, датам и цене; карточки отелей.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _cityController = TextEditingController();
  String? _city;
  DateTimeRange? _dates;
  int? _maxPrice;
  final Set<String> _amenities = {};
  String _sort = 'default';

  List<String> _cities = [];
  final Map<int, Hotel> _hotels = {};
  late Future<List<HotelGroup>> _results;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_cities.isEmpty) {
      _results = _search();
      _loadCities();
    }
  }

  @override
  void dispose() {
    _cityController.dispose();
    super.dispose();
  }

  Future<void> _loadCities() async {
    try {
      final rooms = await AppScope.api(context).search(pageSize: 100);
      if (!mounted) return;
      setState(() => _cities = {for (final r in rooms) r.city}.toList()..sort());
    } catch (_) {
      // Чипы городов — не критично, поиск работает и без них.
    }
  }

  Future<List<HotelGroup>> _search() async {
    final api = AppScope.api(context);
    final rooms = await api.search(
      city: _city,
      checkIn: _dates?.start,
      checkOut: _dates?.end,
      maxPrice: _maxPrice,
      amenities: _amenities.toList()..sort(),
      sort: _sort,
    );
    final groups = HotelGroup.fromRooms(rooms);
    // Рейтинг и адрес — из карточки отеля (по одному запросу на отель, с кэшем).
    final missing = groups.where((g) => !_hotels.containsKey(g.hotelId)).toList();
    final loaded = await Future.wait(
      missing.map((g) => api.hotel(g.hotelId).then<Hotel?>((h) => h, onError: (_) => null)),
    );
    for (final h in loaded.whereType<Hotel>()) {
      _hotels[h.id] = h;
    }
    return groups;
  }

  void _refresh() {
    final next = _search();
    // Ошибку покажет FutureBuilder; здесь только не даём ей стать «необработанной».
    next.ignore();
    setState(() {
      _results = next;
    });
  }

  void _setCity(String? city) {
    _city = (city == null || city.trim().isEmpty) ? null : city.trim();
    _cityController.text = _city ?? '';
    _refresh();
  }

  Future<void> _pickDates() async {
    final now = today();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      initialDateRange: _dates,
      helpText: tr('Даты проживания'),
      saveText: tr('Готово'),
    );
    if (picked != null && picked.duration.inDays >= 1) {
      _dates = picked;
      _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        color: context.palette.ink,
        onRefresh: () async {
          _refresh();
          await _results.catchError((_) => <HotelGroup>[]);
        },
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(color: AppColors.onYellow, borderRadius: BorderRadius.circular(11)),
                          child: const Icon(Icons.apartment_rounded, color: AppColors.yellow, size: 20),
                        ),
                        const SizedBox(width: 10),
                        Text(tr('Отели'), style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _SearchCard(
                      cityController: _cityController,
                      dates: _dates,
                      onSubmitCity: _setCity,
                      onPickDates: _pickDates,
                      onClearDates: () {
                        _dates = null;
                        _refresh();
                      },
                    ),
                  ],
                ),
              ),
            ),
            const SliverToBoxAdapter(
              child: Padding(padding: EdgeInsets.only(top: 16), child: PublicPromos()),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Column(
                  children: [
                    _ChipsRow(
                      children: [
                        FilterChipPill(label: tr('Все города'), selected: _city == null, onTap: () => _setCity(null)),
                        for (final c in _cities)
                          FilterChipPill(
                            label: c,
                            selected: _city?.toLowerCase() == c.toLowerCase(),
                            onTap: () => _setCity(c),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _ChipsRow(
                      children: [
                        for (final p in _priceFilters)
                          FilterChipPill(
                            label: tr('до {0} \$', [p]),
                            selected: _maxPrice == p,
                            onTap: () {
                              _maxPrice = _maxPrice == p ? null : p;
                              _refresh();
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _ChipsRow(
                      children: [
                        for (final a in amenities)
                          FilterChipPill(
                            label: tr(a.label),
                            icon: a.icon,
                            selected: _amenities.contains(a.code),
                            onTap: () {
                              if (!_amenities.remove(a.code)) _amenities.add(a.code);
                              _refresh();
                            },
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            FutureBuilder<List<HotelGroup>>(
              future: _results,
              builder: (context, snap) {
                if (snap.hasError) {
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: MessageView.error(snap.error!, onRetry: _refresh),
                  );
                }
                if (!snap.hasData) {
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(child: CircularProgressIndicator(color: context.palette.ink)),
                  );
                }
                final groups = snap.data!;
                if (groups.isEmpty) {
                  return SliverFillRemaining(
                    hasScrollBody: false,
                    child: MessageView(
                      icon: Icons.search_off_rounded,
                      title: tr('Ничего не нашлось'),
                      text: tr('На эти даты свободных номеров нет. Попробуйте другие даты, город или цену.'),
                    ),
                  );
                }
                Widget card(HotelGroup g) => HotelCard(
                  group: g,
                  hotel: _hotels[g.hotelId],
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => HotelScreen(hotelId: g.hotelId, initialDates: _dates),
                    ),
                  ),
                );
                final title = Row(
                  children: [
                    Expanded(
                      child: Text(tr('{0} · {1}', [_city ?? 'Все отели', groups.length]), style: text.headlineMedium),
                    ),
                    _SortButton(
                      value: _sort,
                      onChanged: (v) {
                        _sort = v;
                        _refresh();
                      },
                    ),
                  ],
                );
                // Снизу — место под плавающую панель вкладок.
                final padding = EdgeInsets.fromLTRB(16, 20, 16, 24 + MediaQuery.paddingOf(context).bottom);
                return SliverLayoutBuilder(
                  builder: (context, constraints) {
                    final columns = gridColumns(constraints.crossAxisExtent);
                    if (columns == 1) {
                      return SliverPadding(
                        padding: padding,
                        sliver: SliverList.separated(
                          itemCount: groups.length + 1,
                          separatorBuilder: (_, _) => const SizedBox(height: 24),
                          itemBuilder: (context, i) => i == 0 ? title : card(groups[i - 1]),
                        ),
                      );
                    }
                    // Развёрнутый складной / планшет: карточки отелей сеткой.
                    return SliverPadding(
                      padding: padding,
                      sliver: SliverMainAxisGroup(
                        slivers: [
                          SliverToBoxAdapter(
                            child: Padding(padding: const EdgeInsets.only(bottom: 20), child: title),
                          ),
                          SliverGrid.builder(
                            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: columns,
                              crossAxisSpacing: 16,
                              mainAxisSpacing: 24,
                              mainAxisExtent: HotelCard.gridExtent,
                            ),
                            itemCount: groups.length,
                            itemBuilder: (context, i) => card(groups[i]),
                          ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SearchCard extends StatelessWidget {
  const _SearchCard({
    required this.cityController,
    required this.dates,
    required this.onSubmitCity,
    required this.onPickDates,
    required this.onClearDates,
  });

  final TextEditingController cityController;
  final DateTimeRange? dates;
  final ValueChanged<String> onSubmitCity;
  final VoidCallback onPickDates;
  final VoidCallback onClearDates;

  @override
  Widget build(BuildContext context) {
    final d = dates;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFFFFDD2D), Color(0xFFFFEB80)]),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            tr('Куда поедем?'),
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: AppColors.onYellow),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: cityController,
            textInputAction: TextInputAction.search,
            onSubmitted: onSubmitCity,
            decoration: InputDecoration(
              fillColor: context.palette.surface,
              hintText: tr('Город'),
              prefixIcon: Icon(Icons.place_outlined),
            ),
          ),
          const SizedBox(height: 8),
          Material(
            color: context.palette.surface,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: onPickDates,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                child: Row(
                  children: [
                    const Icon(Icons.calendar_today_outlined, size: 22),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        d == null
                            ? tr('Заезд — выезд')
                            : '${shortDate(d.start)} — ${shortDate(d.end)}, ${nightsLabel(d.duration.inDays)}',
                        style: TextStyle(
                          fontSize: 16,
                          color: d == null ? context.palette.textSecondary : context.palette.ink,
                          fontWeight: d == null ? FontWeight.w400 : FontWeight.w600,
                        ),
                      ),
                    ),
                    if (d != null)
                      GestureDetector(onTap: onClearDates, child: const Icon(Icons.close_rounded, size: 20)),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              // На жёлтом блоке кнопка всегда тёмная — в обеих темах.
              style: FilledButton.styleFrom(backgroundColor: AppColors.onYellow, foregroundColor: Colors.white),
              onPressed: () {
                FocusScope.of(context).unfocus();
                onSubmitCity(cityController.text);
              },
              icon: const Icon(Icons.search_rounded),
              label: Text(tr('Найти')),
            ),
          ),
        ],
      ),
    );
  }
}

/// Сортировка выдачи: иконка с подписью, по нажатию — меню вариантов.
class _SortButton extends StatelessWidget {
  const _SortButton({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final active = value != 'default';
    return PopupMenuButton<String>(
      tooltip: tr('Сортировка'),
      initialValue: value,
      onSelected: onChanged,
      itemBuilder: (_) => [
        for (final e in sorts.entries)
          CheckedPopupMenuItem(value: e.key, checked: e.key == value, child: Text(tr(e.value))),
      ],
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: active ? context.palette.ink : context.palette.gray,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.swap_vert_rounded, size: 20, color: active ? context.palette.onInk : context.palette.ink),
            if (active) ...[
              const SizedBox(width: 4),
              Text(
                tr(sorts[value]!),
                style: TextStyle(color: context.palette.onInk, fontWeight: FontWeight.w600),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ChipsRow extends StatelessWidget {
  const _ChipsRow({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 42,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: children.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) => children[i],
      ),
    );
  }
}

class HotelCard extends StatelessWidget {
  const HotelCard({super.key, required this.group, required this.onTap, this.hotel});

  final HotelGroup group;
  final Hotel? hotel;
  final VoidCallback onTap;

  /// Высота карточки в сетке: обложка 170 + три строки текста.
  static const gridExtent = 262.0;

  @override
  Widget build(BuildContext context) {
    final cheapest = group.cheapest;
    final types = {for (final r in group.rooms) roomTypeLabel(r.roomType)}.join(', ');
    final h = hotel;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HotelCover(
            seed: group.hotelId,
            photo: h?.cover,
            child: Stack(
              children: [
                Positioned(top: 12, left: 12, child: Pill(text: tr('{0} свободно', [roomsLabel(group.freeRooms)]))),
                Positioned(top: 10, right: 10, child: FavoriteHeart(hotelId: group.hotelId, size: 38)),
                if (h != null && h.rating > 0)
                  Positioned(
                    bottom: 12,
                    left: 12,
                    child: Pill(
                      text: h.rating.toStringAsFixed(1),
                      icon: Icons.star_rounded,
                      iconColor: const Color(0xFFFFB800),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  group.hotelName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  [group.city, if (h != null && h.address.isNotEmpty) h.address, types].join(' · '),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: context.palette.textSecondary, fontSize: 14),
                ),
                const SizedBox(height: 4),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(text: tr('от ')),
                      TextSpan(
                        text: money(cheapest.pricePerNight, cheapest.currency),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      TextSpan(
                        text: tr(' за ночь'),
                        style: TextStyle(color: context.palette.textSecondary),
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
