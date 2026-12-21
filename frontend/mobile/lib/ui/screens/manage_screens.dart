import 'package:material_ui/material_ui.dart';

import '../../core/amenities.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../widgets/common.dart';

/// «Мои отели»: менеджер видит и изменяет свои отели, админ — все.
class ManageHotelsScreen extends StatefulWidget {
  const ManageHotelsScreen({super.key});

  @override
  State<ManageHotelsScreen> createState() => _ManageHotelsScreenState();
}

class _ManageHotelsScreenState extends State<ManageHotelsScreen> {
  List<MyHotel>? _hotels;
  Object? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_hotels == null && _error == null) _load();
  }

  Future<void> _load() async {
    try {
      final hotels = await AppScope.api(context).myHotels();
      if (mounted) {
        setState(() {
          _hotels = hotels;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    try {
      await action();
      if (!mounted) return;
      showMessage(context, done);
      await _load();
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    }
  }

  Future<bool> _confirm(String text) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          content: Text(text),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Отмена')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Удалить')),
          ],
        ),
      ) ??
      false;

  Future<void> _editHotel([Hotel? hotel]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => HotelFormSheet(hotel: hotel),
    );
    if (saved == true) await _load();
  }

  Future<void> _editRoom(int hotelId, [RoomAdmin? room]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => RoomFormSheet(hotelId: hotelId, room: room),
    );
    if (saved == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = AppScope.auth(context).user?.isAdmin ?? false;
    final hotels = _hotels;
    return Scaffold(
      appBar: AppBar(title: Text(isAdmin ? 'Все отели' : 'Мои отели')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editHotel(),
        backgroundColor: AppColors.yellow,
        foregroundColor: AppColors.onYellow,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Отель'),
      ),
      body: _error != null
          ? MessageView.error(_error!, onRetry: _load)
          : hotels == null
          ? Center(child: CircularProgressIndicator(color: context.palette.ink))
          : hotels.isEmpty
          ? const MessageView(
              icon: Icons.apartment_rounded,
              title: 'Отелей пока нет',
              text: 'Добавьте отель, затем номера — и он появится в поиске',
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                itemCount: hotels.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, i) {
                  final item = hotels[i];
                  final h = item.hotel;
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(color: context.palette.gray, borderRadius: BorderRadius.circular(24)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(h.name, style: Theme.of(context).textTheme.titleLarge)),
                            IconButton(
                              tooltip: 'Изменить отель',
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _editHotel(h),
                            ),
                            IconButton(
                              tooltip: 'Удалить отель',
                              icon: const Icon(Icons.delete_outline_rounded, color: AppColors.red),
                              onPressed: () async {
                                if (await _confirm('Удалить «${h.name}» вместе с номерами?')) {
                                  await _run(() => AppScope.api(context).deleteHotel(h.id), 'Отель удалён');
                                }
                              },
                            ),
                          ],
                        ),
                        Text(
                          '${h.city}, ${h.address} · ★ ${h.reviewsCount > 0 ? h.rating.toStringAsFixed(1) : '—'}'
                          '${isAdmin ? ' · владелец id ${h.ownerId ?? '—'}' : ''}',
                          style: TextStyle(color: context.palette.textSecondary),
                        ),
                        const SizedBox(height: 8),
                        for (final r in item.rooms)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.bed_outlined),
                            title: Text(roomTypeLabel(r.roomType)),
                            subtitle: Text(
                              '${money(r.pricePerNight, r.currency)} / ночь · сдаётся ${r.availableRooms} из ${r.totalRooms}',
                            ),
                            onTap: () => _editRoom(h.id, r),
                            trailing: IconButton(
                              tooltip: 'Удалить номер',
                              icon: const Icon(Icons.close_rounded),
                              onPressed: () async {
                                if (await _confirm('Удалить эту категорию номеров?')) {
                                  await _run(() => AppScope.api(context).deleteRoom(r.id), 'Номер удалён');
                                }
                              },
                            ),
                          ),
                        TextButton.icon(
                          onPressed: () => _editRoom(h.id),
                          icon: const Icon(Icons.add_rounded),
                          label: const Text('Добавить номера'),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
    );
  }
}

/// Форма отеля: создание (hotel == null) и редактирование.
class HotelFormSheet extends StatefulWidget {
  const HotelFormSheet({super.key, this.hotel});

  final Hotel? hotel;

  @override
  State<HotelFormSheet> createState() => _HotelFormSheetState();
}

class _HotelFormSheetState extends State<HotelFormSheet> {
  final _form = GlobalKey<FormState>();
  late final _fields = {
    'name': TextEditingController(text: widget.hotel?.name),
    'city': TextEditingController(text: widget.hotel?.city),
    'country': TextEditingController(text: widget.hotel?.country ?? 'TJ'),
    'address': TextEditingController(text: widget.hotel?.address),
    'description': TextEditingController(text: widget.hotel?.description),
  };
  static const _labels = {
    'name': 'Название',
    'city': 'Город',
    'country': 'Страна',
    'address': 'Адрес',
    'description': 'Описание',
  };
  late final Set<String> _amenities = {...?widget.hotel?.amenities};
  // Ссылки на фото — по одной в строке, первая станет обложкой.
  late final _photos = TextEditingController(text: widget.hotel?.photos.join('\n'));
  bool _saving = false;

  @override
  void dispose() {
    for (final c in _fields.values) {
      c.dispose();
    }
    _photos.dispose();
    super.dispose();
  }

  List<String> get _photoList => [
    for (final line in _photos.text.split('\n'))
      if (line.trim().isNotEmpty) line.trim(),
  ];

  String? _validatePhotos(String? _) {
    final list = _photoList;
    if (list.length > 8) return 'Не больше 8 фото';
    final bad = list.where((u) => !RegExp(r'^https?://\S+$').hasMatch(u));
    return bad.isEmpty ? null : 'Ссылка должна начинаться с http:// или https://';
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await AppScope.api(context).saveHotel({
        for (final e in _fields.entries) e.key: e.value.text.trim(),
        'amenities': [
          for (final a in amenities)
            if (_amenities.contains(a.code)) a.code,
        ],
        'photos': _photoList.toSet().toList(),
      }, id: widget.hotel?.id);
      if (!mounted) return;
      showMessage(context, widget.hotel == null ? 'Отель создан' : 'Отель сохранён');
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
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.hotel == null ? 'Новый отель' : 'Изменить отель',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 16),
              for (final e in _fields.entries) ...[
                TextFormField(
                  controller: e.value,
                  maxLines: e.key == 'description' ? 3 : 1,
                  decoration: InputDecoration(labelText: _labels[e.key]),
                  validator: (v) =>
                      e.key == 'description' || (v?.trim().isNotEmpty ?? false) ? null : 'Обязательное поле',
                ),
                const SizedBox(height: 12),
              ],
              Text('Удобства', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final a in amenities)
                    FilterChip(
                      avatar: Icon(a.icon, size: 18),
                      label: Text(a.label),
                      selected: _amenities.contains(a.code),
                      onSelected: (on) => setState(() => on ? _amenities.add(a.code) : _amenities.remove(a.code)),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _photos,
                minLines: 2,
                maxLines: 5,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: 'Фото (ссылки)',
                  hintText: 'https://…/photo.jpg — по одной в строке',
                  helperText: 'Первая ссылка — обложка, до 8 фото',
                ),
                validator: _validatePhotos,
              ),
              const SizedBox(height: 12),
              Text(
                'Рейтинг считается автоматически по оценкам гостей',
                style: TextStyle(color: context.palette.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(widget.hotel == null ? 'Создать' : 'Сохранить'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Форма категории номеров: создание (room == null) и редактирование.
class RoomFormSheet extends StatefulWidget {
  const RoomFormSheet({super.key, required this.hotelId, this.room});

  final int hotelId;
  final RoomAdmin? room;

  @override
  State<RoomFormSheet> createState() => _RoomFormSheetState();
}

class _RoomFormSheetState extends State<RoomFormSheet> {
  final _form = GlobalKey<FormState>();
  late String _type = widget.room?.roomType ?? 'standard';
  late String _currency = widget.room?.currency ?? 'USD';
  late final _price = TextEditingController(text: widget.room?.pricePerNight.toString() ?? '100');
  late final _total = TextEditingController(text: '${widget.room?.totalRooms ?? 5}');
  late final _available = TextEditingController(text: '${widget.room?.availableRooms ?? 5}');
  bool _saving = false;

  @override
  void dispose() {
    _price.dispose();
    _total.dispose();
    _available.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await AppScope.api(context).saveRoom(
        {
          'room_type': _type,
          'price_per_night': double.parse(_price.text.replaceAll(',', '.')),
          'currency': _currency,
          'total_rooms': int.parse(_total.text),
          'available_rooms': int.parse(_available.text),
        },
        hotelId: widget.hotelId,
        roomId: widget.room?.id,
      );
      if (!mounted) return;
      showMessage(context, widget.room == null ? 'Номера добавлены' : 'Номер сохранён');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final types = {...roomTypes.keys, _type};
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.room == null ? 'Новые номера' : 'Изменить номер',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _type,
                decoration: const InputDecoration(labelText: 'Тип'),
                items: [for (final t in types) DropdownMenuItem(value: t, child: Text(roomTypeLabel(t)))],
                onChanged: (v) => setState(() => _type = v ?? _type),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextFormField(
                      controller: _price,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Цена за ночь'),
                      validator: (v) =>
                          (double.tryParse((v ?? '').replaceAll(',', '.')) ?? -1) >= 0 ? null : 'Число ≥ 0',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: DropdownButtonFormField<String>(
                      initialValue: _currency,
                      decoration: const InputDecoration(labelText: 'Валюта'),
                      items: [
                        for (final c in {'USD', 'EUR', 'RUB', 'TJS', _currency})
                          DropdownMenuItem(value: c, child: Text(c)),
                      ],
                      onChanged: (v) => setState(() => _currency = v ?? _currency),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _total,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Всего номеров'),
                      validator: (v) => (int.tryParse(v ?? '') ?? 0) >= 1 ? null : 'Минимум 1',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _available,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Из них сдаётся'),
                      validator: (v) {
                        final n = int.tryParse(v ?? '');
                        if (n == null || n < 0) return 'Число ≥ 0';
                        if (n > (int.tryParse(_total.text) ?? 0)) return 'Больше общего';
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(widget.room == null ? 'Добавить' : 'Сохранить'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Заявки на роль менеджера (только админ): принять или отклонить.
class ManagerRequestsScreen extends StatefulWidget {
  const ManagerRequestsScreen({super.key});

  @override
  State<ManagerRequestsScreen> createState() => _ManagerRequestsScreenState();
}

class _ManagerRequestsScreenState extends State<ManagerRequestsScreen> {
  String _status = 'pending';
  List<User>? _users;
  Object? _error;
  int? _busyId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_users == null && _error == null) _load();
  }

  Future<void> _load() async {
    try {
      final users = await AppScope.api(context).managerRequests(status: _status);
      if (mounted) {
        setState(() {
          _users = users;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _decide(User user, bool approve) async {
    setState(() => _busyId = user.id);
    try {
      await AppScope.api(context).decideManager(user.id, approve: approve);
      if (!mounted) return;
      showMessage(context, approve ? '${user.email} теперь менеджер' : 'Заявка отклонена');
      await _load();
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  static const _statusLabel = {'pending': 'ждёт', 'approved': 'одобрена', 'rejected': 'отклонена'};

  @override
  Widget build(BuildContext context) {
    final users = _users;
    return Scaffold(
      appBar: AppBar(title: const Text('Заявки менеджеров')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 'pending', label: Text('Новые')),
                ButtonSegment(value: 'approved', label: Text('Да')),
                ButtonSegment(value: 'rejected', label: Text('Нет')),
                ButtonSegment(value: 'all', label: Text('Все')),
              ],
              selected: {_status},
              onSelectionChanged: (v) {
                setState(() {
                  _status = v.first;
                  _users = null;
                });
                _load();
              },
            ),
          ),
          Expanded(
            child: _error != null
                ? MessageView.error(_error!, onRetry: _load)
                : users == null
                ? Center(child: CircularProgressIndicator(color: context.palette.ink))
                : users.isEmpty
                ? const MessageView(icon: Icons.how_to_reg_outlined, title: 'Заявок нет')
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: users.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, i) {
                        final u = users[i];
                        final busy = _busyId == u.id;
                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: context.palette.gray,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(child: Text(u.displayName, style: Theme.of(context).textTheme.titleMedium)),
                                  if (u.managerStatus != null) Text(_statusLabel[u.managerStatus] ?? ''),
                                ],
                              ),
                              Text(
                                '${u.email}${u.phone == null ? '' : ' · ${u.phone}'}',
                                style: TextStyle(color: context.palette.textSecondary),
                              ),
                              if (u.hasPendingRequest) ...[
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    Expanded(
                                      child: FilledButton(
                                        onPressed: busy ? null : () => _decide(u, true),
                                        child: const Text('Принять'),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: OutlinedButton(
                                        onPressed: busy ? null : () => _decide(u, false),
                                        child: const Text('Отклонить'),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        );
                      },
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
