import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/amenities.dart';
import '../../core/config.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/api_client.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../widgets/common.dart';
import 'auth_screens.dart';
import 'chat_screens.dart';

import 'package:hotel_booking/l10n/l10n.dart';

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

  // Скидки: промокод + уровень бонусов (сервер считает так же, вместе не больше 50%).
  PromoCode? _promo;
  Loyalty? _loyalty;
  int get _loyaltyPercent => _loyalty?.level.discountPercent ?? 0;
  int get _discountPercent => ((_promo?.percent ?? 0) + _loyaltyPercent).clamp(0, 50);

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
    final signedIn = AppScope.read(context).isAuthenticated;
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
      Loyalty? loyalty;
      if (signedIn) {
        try {
          loyalty = await api.loyalty();
        } catch (_) {
          // без бонусов цена просто без скидки уровня
        }
      }
      if (!mounted) return;
      setState(() {
        _hotel = hotel;
        _rooms = rooms;
        _loyalty = loyalty;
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

  /// После отзыва средняя оценка меняется — перечитываем отель.
  Future<void> _reloadHotel() async {
    try {
      final hotel = await AppScope.api(context).hotel(widget.hotelId);
      if (mounted) setState(() => _hotel = hotel);
    } on ApiException {
      // не критично: оценка обновится при следующем открытии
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
      helpText: tr('Даты проживания'),
      saveText: tr('Готово'),
    );
    if (picked != null && picked.duration.inDays >= 1) {
      _dates = picked;
      await _load();
    }
  }

  /// Вход, если пользователь ещё не вошёл. true — можно продолжать.
  Future<bool> _ensureLogin() async {
    if (AppScope.read(context).isAuthenticated) return true;
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const LoginScreen()));
    if (ok == true && mounted) unawaited(_load());
    return ok == true && mounted;
  }

  Future<void> _enterPromo() async {
    if (!await _ensureLogin()) return;
    if (!mounted) return;
    final code = await showDialog<String>(context: context, builder: (_) => const _PromoDialog());
    if (code == null || code.trim().isEmpty || !mounted) return;
    try {
      final promo = await AppScope.api(context).checkPromo(code);
      if (!mounted) return;
      setState(() => _promo = promo);
      showMessage(context, tr('Промокод {0}: скидка {1}%', [promo.code, promo.percent]));
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  Future<void> _joinWaitlist(Room room) async {
    final dates = _dates;
    if (dates == null || !await _ensureLogin()) return;
    if (!mounted) return;
    try {
      await AppScope.api(context).joinWaitlist(room.id, dates.start, dates.end);
      if (mounted) showMessage(context, tr('Вы в листе ожидания. Напишем на email, как только номер освободится.'));
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  Future<void> _writeToHotel() async {
    if (!await _ensureLogin()) return;
    if (!mounted) return;
    try {
      final thread = await AppScope.read(context).chat.startWithHotel(widget.hotelId);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChatScreen(thread: thread)));
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  Future<void> _book() async {
    final room = _selected;
    final dates = _dates;
    if (room == null) return;
    if (dates == null) return _pickDates();

    if (!await _ensureLogin() || !mounted) return;

    setState(() => _booking = true);
    try {
      final booking = await AppScope.api(context).createBooking(
        roomId: room.id,
        checkIn: dates.start,
        checkOut: dates.end,
        idempotencyKey: _idempotencyKey,
        promoCode: _promo?.code,
      );
      _idempotencyKey = uuidV4();
      if (!mounted) return;
      setState(() {
        _selectedId = null;
        _promo = null;
      });
      await _showConfirmed(booking);
      if (mounted) _load();
    } on ApiException catch (e) {
      // Ошибка однозначная (нет мест и т.п.) — следующая попытка с новым ключом.
      if (e.status > 0 && e.status < 500) _idempotencyKey = uuidV4();
      if (!mounted) return;
      showMessage(context, e.message, error: true);
      if (e.code == 'ROOM_NOT_AVAILABLE') _load();
      if (e.code.startsWith('PROMO_CODE_')) setState(() => _promo = null);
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
              Text(tr('Бронь подтверждена'), style: Theme.of(context).textTheme.headlineMedium),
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
                    if (b.discount > 0)
                      Text(
                        tr('Скидка {0}{1}{2}', [
                          money(b.discount, b.currency),
                          b.promoCode == null ? '' : ' · промокод ${b.promoCode}',
                          b.loyaltyPercent > 0 ? ' · бонусы ${b.loyaltyPercent}%' : '',
                        ]),
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w600, fontSize: 13),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Text(
                tr('Подтверждение отправлено на email'),
                style: TextStyle(color: context.palette.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: () => Navigator.pop(context), child: Text(tr('Отлично'))),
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
                  actions: [
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: FavoriteHeart(hotelId: widget.hotelId),
                    ),
                  ],
                  flexibleSpace: FlexibleSpaceBar(
                    background: HotelCover(
                      seed: widget.hotelId,
                      photo: hotel?.cover,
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
                                    text: hotel.reviewsCount > 0
                                        ? '${hotel.rating.toStringAsFixed(1)} · ${hotel.reviewsCount}'
                                        : tr('Нет отзывов'),
                                    iconColor: const Color(0xFFFFB800),
                                  ),
                                  _InfoChip(icon: Icons.place_outlined, text: '${hotel.city}, ${hotel.address}'),
                                ],
                              ),
                              if (hotel.photos.length > 1) ...[
                                const SizedBox(height: 14),
                                _PhotoStrip(photos: hotel.photos, seed: hotel.id),
                              ],
                              if (hotel.amenities.isNotEmpty) ...[
                                const SizedBox(height: 14),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final code in hotel.amenities)
                                      _InfoChip(icon: amenity(code).icon, text: amenity(code).label),
                                  ],
                                ),
                              ],
                              if (hotel.description.isNotEmpty) ...[
                                const SizedBox(height: 12),
                                Text(hotel.description, style: const TextStyle(fontSize: 16, height: 1.35)),
                              ],
                              const SizedBox(height: 12),
                              Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: OutlinedButton.icon(
                                  onPressed: _writeToHotel,
                                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                                  label: Text(tr('Написать отелю')),
                                ),
                              ),
                              const SizedBox(height: 16),
                              _DatesTile(dates: dates, onTap: _pickDates),
                              const SizedBox(height: 20),
                              Text(tr('Номера'), style: Theme.of(context).textTheme.headlineMedium),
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
                          onWaitlist: dates == null ? null : () => _joinWaitlist(room),
                        );
                      },
                    ),
                  ),
                if (hotel != null)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                      child: HotelReviews(hotel: hotel, onChanged: _reloadHotel),
                    ),
                  ),
              ],
            ),
      bottomNavigationBar: selected == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (dates != null)
                      _DiscountRow(
                        promo: _promo,
                        loyaltyPercent: _loyaltyPercent,
                        discount: selected.pricePerNight * nights * _discountPercent / 100,
                        currency: selected.currency,
                        onEnter: _enterPromo,
                        onRemove: () => setState(() => _promo = null),
                      ),
                    FilledButton(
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
                                    dates == null
                                        ? tr('Выберите даты')
                                        : tr('Забронировать · {0}', [nightsLabel(nights)]),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (dates != null)
                                  Text(
                                    money(
                                      selected.pricePerNight * nights * (100 - _discountPercent) / 100,
                                      selected.currency,
                                    ),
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

/// Лента фото отеля; по нажатию — просмотр на весь экран с листанием.
class _PhotoStrip extends StatelessWidget {
  const _PhotoStrip({required this.photos, required this.seed});

  final List<String> photos;
  final int seed;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 84,
    child: ListView.separated(
      scrollDirection: Axis.horizontal,
      itemCount: photos.length,
      separatorBuilder: (_, _) => const SizedBox(width: 8),
      itemBuilder: (context, i) => Semantics(
        button: true,
        label: tr('Фото {0} из {1}', [i + 1, photos.length]),
        child: GestureDetector(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              fullscreenDialog: true,
              builder: (_) => _PhotoViewer(photos: photos, initial: i),
            ),
          ),
          child: SizedBox(
            width: 120,
            child: HotelCover(seed: seed + i, photo: photos[i], height: 84, radius: 16),
          ),
        ),
      ),
    ),
  );
}

class _PhotoViewer extends StatelessWidget {
  const _PhotoViewer({required this.photos, required this.initial});

  final List<String> photos;
  final int initial;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
    body: PageView.builder(
      controller: PageController(initialPage: initial),
      itemCount: photos.length,
      itemBuilder: (_, i) => InteractiveViewer(
        child: Center(
          child: Image.network(
            AppConfig.mediaUrl(photos[i]),
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Icon(Icons.broken_image_outlined, color: Colors.white54, size: 64),
          ),
        ),
      ),
    ),
  );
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
                      d == null ? tr('Выберите даты') : '${shortDate(d.start)} — ${shortDate(d.end)}',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                    Text(
                      d == null ? tr('Покажем свободные номера на весь период') : nightsLabel(d.duration.inDays),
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
  const _RoomTile({
    required this.room,
    required this.hasDates,
    required this.selected,
    required this.onTap,
    this.onWaitlist,
  });

  final Room room;
  final bool hasDates;
  final bool selected;
  final VoidCallback onTap;

  /// Номер занят на выбранные даты — «Сообщить, когда освободится».
  final VoidCallback? onWaitlist;

  @override
  Widget build(BuildContext context) {
    final soldOut = room.availableRooms < 1;
    final tile = _tile(context, soldOut);
    if (!soldOut || onWaitlist == null) return tile;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tile,
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: FilledButton.tonalIcon(
            onPressed: onWaitlist,
            icon: const Icon(Icons.notifications_active_outlined, size: 18),
            label: Text(tr('Сообщить, когда освободится')),
          ),
        ),
      ],
    );
  }

  Widget _tile(BuildContext context, bool soldOut) {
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
                            ? tr('Нет свободных на эти даты')
                            : tr('{0}: {1}', [hasDates ? 'На ваши даты' : 'Сегодня', roomsLabel(room.availableRooms)]),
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
                    Text(tr('за ночь'), style: TextStyle(color: context.palette.textSecondary, fontSize: 12)),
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

/// Оценки и отзывы. Оставить отзыв может гость с бронью в этом отеле.
class HotelReviews extends StatefulWidget {
  const HotelReviews({super.key, required this.hotel, this.onChanged});

  final Hotel hotel;
  final VoidCallback? onChanged;

  @override
  State<HotelReviews> createState() => _HotelReviewsState();
}

class _HotelReviewsState extends State<HotelReviews> {
  List<Review>? _reviews;
  bool _canReview = false;
  int? _loadedFor;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final userId = AppScope.auth(context).user?.id;
    if (_reviews == null || _loadedFor != userId) {
      _loadedFor = userId;
      _load();
    }
  }

  Future<void> _load() async {
    final api = AppScope.api(context);
    final loggedIn = AppScope.read(context).isAuthenticated;
    try {
      final reviews = await api.reviews(widget.hotel.id);
      var canReview = false;
      if (loggedIn) {
        final bookings = await api.bookings();
        canReview = bookings.any((b) => b.hotelId == widget.hotel.id && b.status == BookingStatus.confirmed);
      }
      if (mounted) {
        setState(() {
          _reviews = reviews;
          _canReview = canReview;
        });
      }
    } on ApiException {
      if (mounted) setState(() => _reviews ??= []);
    }
  }

  Future<void> _write(Review? mine) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ReviewSheet(hotelId: widget.hotel.id, mine: mine),
    );
    if (saved == true) {
      await _load();
      widget.onChanged?.call();
    }
  }

  Future<void> _reply(Review r) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _ReplySheet(review: r),
    );
    if (saved == true) await _load();
  }

  Future<void> _delete(Review r) async {
    try {
      await AppScope.api(context).deleteReview(r.id);
      if (!mounted) return;
      showMessage(context, tr('Отзыв удалён'));
      await _load();
      widget.onChanged?.call();
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = AppScope.auth(context).user;
    final reviews = _reviews;
    final mine = reviews?.where((r) => r.userId == user?.id).firstOrNull;
    final h = widget.hotel;
    // Отвечать на отзывы может владелец отеля и администратор (как на сайте).
    final canReply = user != null && (user.isAdmin || (user.isManager && h.ownerId == user.id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(tr('Отзывы'), style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(width: 10),
            if (h.reviewsCount > 0) ...[
              const Icon(Icons.star_rounded, color: Color(0xFFFFB800)),
              Text(
                ' ${h.rating.toStringAsFixed(1)} · ${h.reviewsCount}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        if (user != null && _canReview)
          OutlinedButton.icon(
            onPressed: () => _write(mine),
            icon: const Icon(Icons.rate_review_outlined),
            label: Text(mine == null ? tr('Оставить отзыв') : tr('Изменить мой отзыв')),
          )
        else if (user != null && reviews != null)
          Text(
            tr('Оставить отзыв можно после бронирования в этом отеле'),
            style: TextStyle(color: context.palette.textSecondary),
          ),
        const SizedBox(height: 10),
        if (reviews == null)
          LinearProgressIndicator(color: context.palette.ink)
        else if (reviews.isEmpty)
          Text(tr('Отзывов пока нет'), style: TextStyle(color: context.palette.textSecondary))
        else
          for (final r in reviews)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: context.palette.gray, borderRadius: BorderRadius.circular(18)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(r.author, style: const TextStyle(fontWeight: FontWeight.w700)),
                      ),
                      Stars(r.rating),
                      if (r.userId == user?.id || (user?.isAdmin ?? false))
                        IconButton(
                          tooltip: tr('Удалить отзыв'),
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.delete_outline_rounded, size: 20),
                          onPressed: () => _delete(r),
                        ),
                    ],
                  ),
                  Text(shortDate(r.updatedAt), style: TextStyle(color: context.palette.textSecondary, fontSize: 13)),
                  if (r.comment.isNotEmpty) ...[const SizedBox(height: 6), Text(r.comment)],
                  if (r.reply != null) _ReplyBubble(review: r),
                  if (canReply)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        onPressed: () => _reply(r),
                        icon: const Icon(Icons.reply_rounded, size: 18),
                        label: Text(r.reply == null ? tr('Ответить') : tr('Изменить ответ')),
                      ),
                    ),
                ],
              ),
            ),
      ],
    );
  }
}

/// Звёзды 1–5; с [onChanged] — можно выбрать оценку.
class Stars extends StatelessWidget {
  const Stars(this.value, {super.key, this.onChanged, this.size = 18});

  final int value;
  final ValueChanged<int>? onChanged;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          GestureDetector(
            onTap: onChanged == null ? null : () => onChanged!(i),
            child: Icon(
              i <= value ? Icons.star_rounded : Icons.star_border_rounded,
              key: Key('star-$i'),
              size: size,
              color: const Color(0xFFFFB800),
            ),
          ),
      ],
    );
  }
}

class _ReviewSheet extends StatefulWidget {
  const _ReviewSheet({required this.hotelId, this.mine});

  final int hotelId;
  final Review? mine;

  @override
  State<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<_ReviewSheet> {
  late int _rating = widget.mine?.rating ?? 0;
  late final _comment = TextEditingController(text: widget.mine?.comment);
  bool _saving = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await AppScope.api(context).saveReview(widget.hotelId, rating: _rating, comment: _comment.text.trim());
      if (!mounted) return;
      showMessage(context, widget.mine == null ? tr('Спасибо за отзыв!') : tr('Отзыв обновлён'));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(tr('Оцените отель'), style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 12),
          Center(child: Stars(_rating, size: 40, onChanged: (v) => setState(() => _rating = v))),
          const SizedBox(height: 12),
          TextField(
            controller: _comment,
            maxLines: 4,
            maxLength: 2000,
            decoration: InputDecoration(hintText: tr('Что понравилось, что нет (необязательно)')),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _saving || _rating < 1 ? null : _save,
            child: Text(widget.mine == null ? tr('Отправить') : tr('Сохранить')),
          ),
        ],
      ),
    );
  }
}

/// Ответ отеля под отзывом.
class _ReplyBubble extends StatelessWidget {
  const _ReplyBubble({required this.review});

  final Review review;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 10),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: context.palette.surface,
      borderRadius: BorderRadius.circular(14),
      border: const BorderDirectional(start: BorderSide(color: AppColors.yellow, width: 3)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.apartment_rounded, size: 16),
            const SizedBox(width: 6),
            Text(tr('Ответ отеля'), style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
            if (review.replyAt != null) ...[
              const SizedBox(width: 6),
              Text(shortDate(review.replyAt!), style: TextStyle(color: context.palette.textSecondary, fontSize: 12)),
            ],
          ],
        ),
        const SizedBox(height: 4),
        Text(review.reply!),
      ],
    ),
  );
}

class _ReplySheet extends StatefulWidget {
  const _ReplySheet({required this.review});

  final Review review;

  @override
  State<_ReplySheet> createState() => _ReplySheetState();
}

class _ReplySheetState extends State<_ReplySheet> {
  late final _text = TextEditingController(text: widget.review.reply);
  bool _saving = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save(String text) async {
    setState(() => _saving = true);
    try {
      await AppScope.api(context).replyReview(widget.review.id, text);
      if (!mounted) return;
      showMessage(context, text.trim().isEmpty ? tr('Ответ удалён') : tr('Ответ опубликован'));
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
    child: SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(tr('Ответ на отзыв'), style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 4),
          Text(
            '${widget.review.author}: ${widget.review.comment.isEmpty ? '★' * widget.review.rating : widget.review.comment}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: context.palette.textSecondary),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _text,
            maxLines: 4,
            maxLength: 2000,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(hintText: tr('Спасибо, что выбрали нас…')),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _saving || _text.text.trim().isEmpty ? null : () => _save(_text.text),
            child: Text(tr('Опубликовать')),
          ),
          if (widget.review.reply != null)
            TextButton(
              onPressed: _saving ? null : () => _save(''),
              style: TextButton.styleFrom(foregroundColor: AppColors.red),
              child: Text(tr('Удалить ответ')),
            ),
        ],
      ),
    ),
  );
}

/// Строка над кнопкой брони: промокод и скидка за уровень бонусов.
class _DiscountRow extends StatelessWidget {
  const _DiscountRow({
    required this.promo,
    required this.loyaltyPercent,
    required this.discount,
    required this.currency,
    required this.onEnter,
    required this.onRemove,
  });

  final PromoCode? promo;
  final int loyaltyPercent;
  final double discount;
  final String? currency;
  final VoidCallback onEnter;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final parts = [
      if (promo != null) '${promo!.code} −${promo!.percent}%',
      if (loyaltyPercent > 0) tr('бонусы −{0}%', [loyaltyPercent]),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          const Icon(Icons.local_offer_outlined, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: parts.isEmpty
                ? Text(tr('Нет промокода'), style: TextStyle(color: palette.textSecondary))
                : Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: parts.join(' · ')),
                        TextSpan(
                          text: '  −${money(discount, currency)}',
                          style: const TextStyle(color: AppColors.green, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
          ),
          if (promo == null)
            TextButton(onPressed: onEnter, child: Text(tr('Ввести промокод')))
          else
            TextButton(onPressed: onRemove, child: Text(tr('Убрать'))),
        ],
      ),
    );
  }
}

class _PromoDialog extends StatefulWidget {
  const _PromoDialog();

  @override
  State<_PromoDialog> createState() => _PromoDialogState();
}

class _PromoDialogState extends State<_PromoDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(tr('Промокод')),
    content: TextField(
      controller: _controller,
      autofocus: true,
      textCapitalization: TextCapitalization.characters,
      decoration: InputDecoration(hintText: tr('Например, WELCOME10')),
      onSubmitted: (v) => Navigator.pop(context, v),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Отмена'))),
      FilledButton(onPressed: () => Navigator.pop(context, _controller.text), child: Text(tr('Применить'))),
    ],
  );
}
