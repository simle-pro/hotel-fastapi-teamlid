import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/api_client.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../widgets/common.dart';
import 'auth_screens.dart';

/// Отель как страница ресторана в Яндекс Еде: номера — «меню», внизу — кнопка брони с суммой.
class HotelScreen extends StatefulWidget {
  const HotelScreen({super.key, required this.hotelId, this.initialDates});

  final int hotelId;
  final DateTimeRange? initialDates;

  @override
  State<HotelScreen> createState() => _HotelScreenState();
}

class _HotelScreenState extends State<HotelScreen> {
  Hotel? _hotel;
  List<Room> _rooms = [];
  Object? _error;
  bool _loading = true;
  bool _booking = false;

  DateTimeRange? _dates;
  int? _selectedId;
  // Один Idempotency-Key на попытку: повторное нажатие не создаст вторую бронь.
  String _idempotencyKey = uuidV4();

  @override
  void initState() {
    super.initState();
    _dates = widget.initialDates;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hotel == null && _error == null) _load();
  }

  Future<void> _load() async {
    final api = AppScope.api(context);
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final hotel = await api.hotel(widget.hotelId);
      var rooms = await api.hotelRooms(widget.hotelId);
      final d = _dates;
      if (d != null) {
        // Остаток на выбранные даты (а не на сегодня).
        rooms = await Future.wait(rooms.map((r) => api.room(r.id, d.start, d.end)));
      }
      if (!mounted) return;
      setState(() {
        _hotel = hotel;
        _rooms = rooms;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Room? get _selected => _rooms.where((r) => r.id == _selectedId).firstOrNull;

  Future<void> _pickDates() async {
    final now = today();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
      initialDateRange: _dates,
      helpText: 'Даты проживания',
      saveText: 'Готово',
    );
    if (picked != null && picked.duration.inDays >= 1) {
      _dates = picked;
      await _load();
    }
  }

  Future<void> _book() async {
    final room = _selected;
    final dates = _dates;
    if (room == null) return;
    if (dates == null) return _pickDates();

    final auth = AppScope.read(context);
    if (!auth.isAuthenticated) {
      final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const LoginScreen()));
      if (ok != true || !mounted) return;
    }

    setState(() => _booking = true);
    try {
      final booking = await AppScope.api(context)
          .createBooking(roomId: room.id, checkIn: dates.start, checkOut: dates.end, idempotencyKey: _idempotencyKey);
      _idempotencyKey = uuidV4();
      if (!mounted) return;
      setState(() => _selectedId = null);
      await _showConfirmed(booking);
      if (mounted) _load();
    } on ApiException catch (e) {
      // Ошибка однозначная (нет мест и т.п.) — следующая попытка с новым ключом.
      if (e.status > 0 && e.status < 500) _idempotencyKey = uuidV4();
      if (!mounted) return;
      showMessage(context, e.message, error: true);
      if (e.code == 'ROOM_NOT_AVAILABLE') _load();
    } finally {
      if (mounted) setState(() => _booking = false);
    }
  }

  Future<void> _showConfirmed(Booking b) {
    return showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.check_circle_rounded, size: 72, color: AppColors.green),
              const SizedBox(height: 8),
              Text('Бронь подтверждена', style: Theme.of(context).textTheme.headlineMedium),
              const SizedBox(height: 6),
              Text(
                '№${b.id} · ${b.hotelName ?? ''} · ${nightsLabel(b.nights)}',
                textAlign: TextAlign.center,
                style: TextStyle(color: context.palette.textSecondary),
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: context.palette.gray, borderRadius: BorderRadius.circular(20)),
                child: Column(
                  children: [
                    Text(
                      money(b.totalPrice, b.currency),
                      style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
                    ),
                    Text(
                      '${dayMonth(b.checkIn)} — ${dayMonth(b.checkOut)}',
                      style: TextStyle(color: context.palette.textSecondary),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Подтверждение отправлено на email',
                style: TextStyle(color: context.palette.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Отлично')),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hotel = _hotel;
    final selected = _selected;
    final dates = _dates;
    final nights = dates?.duration.inDays ?? 0;

    return Scaffold(
      body: _error != null
          ? SafeArea(child: MessageView.error(_error!, onRetry: _load))
          : CustomScrollView(
              slivers: [
                SliverAppBar(
                  expandedHeight: 240,
                  pinned: true,
                  backgroundColor: context.palette.surface,
                  leading: Padding(
                    padding: const EdgeInsets.all(8),
                    child: CircleAvatar(
                      backgroundColor: context.palette.surface,
                      child: IconButton(
                        icon: Icon(Icons.arrow_back_rounded, color: context.palette.ink),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ),
                  ),
                  flexibleSpace: FlexibleSpaceBar(
                    background: HotelCover(
                      seed: widget.hotelId,
                      height: 240 + MediaQuery.paddingOf(context).top,
                      radius: 0,
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                    child: hotel == null
                        ? LinearProgressIndicator(color: context.palette.ink)
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(hotel.name, style: Theme.of(context).textTheme.headlineLarge),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  _InfoChip(
                                    icon: Icons.star_rounded,
                                    text: hotel.rating.toStringAsFixed(1),
                                    iconColor: const Color(0xFFFFB800),
                                  ),
                                  _InfoChip(icon: Icons.place_outlined, text: '${hotel.city}, ${hotel.address}'),
                                ],
                              ),
                              if (hotel.description.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                Text(hotel.description, style: const TextStyle(fontSize: 16, height: 1.35)),
                              ],
                              const SizedBox(height: 16),
                              _DatesTile(dates: dates, onTap: _pickDates),
                              const SizedBox(height: 20),
                              Text('Номера', style: Theme.of(context).textTheme.headlineMedium),
                              const SizedBox(height: 12),
                            ],
                          ),
                  ),
                ),
                if (_loading && _rooms.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator(color: context.palette.ink)),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                    sliver: SliverList.separated(
                      itemCount: _rooms.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, i) {
                        final room = _rooms[i];
                        return _RoomTile(
                          room: room,
                          hasDates: dates != null,
                          selected: room.id == _selectedId,
                          onTap: () => setState(() => _selectedId = room.id == _selectedId ? null : room.id),
                        );
                      },
                    ),
                  ),
              ],
            ),
      bottomNavigationBar: selected == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton(
                  onPressed: _booking || selected.availableRooms < 1 ? null : _book,
                  child: _booking
                      ? SizedBox(
                          width: 24,
                          height: 24,
                          child: CircularProgressIndicator(strokeWidth: 2.5, color: context.palette.ink),
                        )
                      : Row(
                          children: [
                            Expanded(
                              child: Text(
                                dates == null ? 'Выберите даты' : 'Забронировать · ${nightsLabel(nights)}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (dates != null) Text(money(selected.pricePerNight * nights, selected.currency)),
                          ],
                        ),
                ),
              ),
            ),
    );
  }
}

class _InfoChip extends StatelessWidget {
  const _InfoChip({required this.icon, required this.text, this.iconColor});

  final IconData icon;
  final String text;
  final Color? iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: context.palette.gray, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: iconColor),
          const SizedBox(width: 4),
          Flexible(
            child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}

class _DatesTile extends StatelessWidget {
  const _DatesTile({required this.dates, required this.onTap});

  final DateTimeRange? dates;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final d = dates;
    return Material(
      color: d == null ? context.palette.yellowSoft : context.palette.gray,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Icon(Icons.calendar_month_rounded),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      d == null ? 'Выберите даты' : '${shortDate(d.start)} — ${shortDate(d.end)}',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                    Text(
                      d == null ? 'Покажем свободные номера на весь период' : nightsLabel(d.duration.inDays),
                      style: TextStyle(color: context.palette.textSecondary),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoomTile extends StatelessWidget {
  const _RoomTile({required this.room, required this.hasDates, required this.selected, required this.onTap});

  final Room room;
  final bool hasDates;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final soldOut = room.availableRooms < 1;
    return Opacity(
      opacity: soldOut ? 0.5 : 1,
      child: Material(
        color: selected ? context.palette.yellowSoft : context.palette.gray,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: selected ? AppColors.yellow : Colors.transparent, width: 2),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: soldOut ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(color: context.palette.surface, borderRadius: BorderRadius.circular(16)),
                  child: const Icon(Icons.bed_outlined, size: 26),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(roomTypeLabel(room.roomType), style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        soldOut
                            ? 'Нет свободных на эти даты'
                            : '${hasDates ? 'На ваши даты' : 'Сегодня'}: ${roomsLabel(room.availableRooms)}',
                        style: TextStyle(color: soldOut ? AppColors.red : context.palette.textSecondary, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      money(room.pricePerNight, room.currency),
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
                    ),
                    Text('за ночь', style: TextStyle(color: context.palette.textSecondary, fontSize: 12)),
                  ],
                ),
                const SizedBox(width: 8),
                Icon(
                  selected ? Icons.check_circle_rounded : Icons.add_circle_outline_rounded,
                  color: selected ? context.palette.ink : context.palette.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
