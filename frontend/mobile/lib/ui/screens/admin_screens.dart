import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/adaptive.dart';
import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/api_client.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../widgets/brand_hero.dart';
import '../widgets/common.dart';
import 'chat_screens.dart';
import 'manage_screens.dart';
import 'stats_screen.dart';

import 'package:hotel_booking/l10n/l10n.dart';

/// Панель управления администратора — как новая админка на сайте:
/// жёлтая шапка с цифрами и крупные разделы ниже.
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  int? _requests;
  int? _hotels;
  int? _rooms;
  int? _promos;
  BookingStats? _stats;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    unawaited(_load());
  }

  Future<void> _load() async {
    final api = AppScope.api(context);
    // Каждая цифра грузится сама: упал один сервис — остальные плитки всё равно видны.
    Future<void> guard(Future<void> Function() f) async {
      try {
        await f();
      } catch (_) {
        // плитка останется с «—»
      }
    }

    await Future.wait([
      guard(() async {
        final r = await api.managerRequests();
        if (mounted) setState(() => _requests = r.length);
      }),
      guard(() async {
        final h = await api.myHotels();
        if (mounted) {
          setState(() {
            _hotels = h.length;
            _rooms = h.fold<int>(0, (sum, x) => sum + x.rooms.length);
          });
        }
      }),
      guard(() async {
        final s = await api.bookingStats();
        if (mounted) setState(() => _stats = s);
      }),
      guard(() async {
        final p = await api.promoCodes();
        if (mounted) setState(() => _promos = p.length);
      }),
    ]);
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final s = _stats;
    final revenue = s == null || s.revenue.isEmpty ? null : s.revenue.first;
    String n(int? v) => v == null ? '—' : '$v';
    final chat = AppScope.auth(context).chat;

    final kpis = [
      HeroStat(
        icon: Icons.how_to_reg_outlined,
        value: n(_requests),
        label: tr('Новые заявки'),
        hint: _requests == 0 ? tr('Всё разобрано') : tr('ждут решения'),
        onTap: () => _open(const ManagerRequestsScreen()),
      ),
      HeroStat(
        icon: Icons.apartment_rounded,
        value: n(_hotels),
        label: tr('Отелей'),
        hint: _rooms == null ? null : tr('{0} всего', [roomsLabel(_rooms!)]),
        onTap: () => _open(const ManageHotelsScreen()),
      ),
      HeroStat(
        icon: Icons.event_available_rounded,
        value: n(s?.total),
        label: tr('Броней'),
        hint: s == null ? null : tr('{0} предстоящих', [s.upcoming]),
        onTap: () => _open(const StatsScreen()),
      ),
      HeroStat(
        icon: Icons.payments_outlined,
        value: revenue == null ? '—' : money(revenue.amount, revenue.currency),
        label: tr('Выручка'),
        hint: s == null ? null : tr('отмен {0}%', [(s.cancelRate * 100).round()]),
        onTap: () => _open(const StatsScreen()),
      ),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(tr('Панель управления'))),
      body: RefreshIndicator(
        color: context.palette.ink,
        onRefresh: _load,
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, 4, 16, 24 + MediaQuery.paddingOf(context).bottom),
          children: [
            Readable(
              maxWidth: 900,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  BrandHero(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(999)),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.verified_user_outlined, size: 14),
                              SizedBox(width: 4),
                              Text(tr('АДМИНИСТРАТОР'), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          tr('Панель управления'),
                          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, height: 1.1),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          tr('Заявки, отели, статистика и промокоды — всё в одном месте'),
                          style: TextStyle(color: BrandHero.muted),
                        ),
                        const SizedBox(height: 16),
                        LayoutBuilder(
                          builder: (context, c) {
                            final cols = c.maxWidth > 560 ? 4 : 2;
                            final w = (c.maxWidth - 10 * (cols - 1)) / cols;
                            return Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [for (final k in kpis) SizedBox(width: w, child: k)],
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  _Section(
                    icon: Icons.how_to_reg_outlined,
                    title: tr('Заявки менеджеров'),
                    text: tr('Принять или отклонить'),
                    badge: (_requests ?? 0) > 0 ? '$_requests' : null,
                    onTap: () => _open(const ManagerRequestsScreen()),
                  ),
                  _Section(
                    icon: Icons.apartment_rounded,
                    title: tr('Отели и номера'),
                    text: tr('Каталог, фото, цены'),
                    onTap: () => _open(const ManageHotelsScreen()),
                  ),
                  _Section(
                    icon: Icons.insights_rounded,
                    title: tr('Статистика'),
                    text: tr('Брони, отмены и выручка'),
                    onTap: () => _open(const StatsScreen()),
                  ),
                  _Section(
                    icon: Icons.local_offer_outlined,
                    title: tr('Промокоды'),
                    text: _promos == null ? tr('Скидки и галочка «Показать всем»') : tr('Всего: {0}', [_promos]),
                    onTap: () => _open(const PromoCodesScreen()),
                  ),
                  ListenableBuilder(
                    listenable: chat,
                    builder: (context, _) => _Section(
                      icon: Icons.chat_bubble_outline_rounded,
                      title: tr('Сообщения гостей'),
                      text: tr('Чат с гостями отелей'),
                      badge: chat.unread > 0 ? '${chat.unread}' : null,
                      onTap: () => _open(const ChatsScreen()),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.icon, required this.title, required this.text, required this.onTap, this.badge});

  final IconData icon;
  final String title;
  final String text;
  final String? badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: palette.gray,
        borderRadius: BorderRadius.circular(24),
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(gradient: BrandHero.gradient, borderRadius: BorderRadius.circular(16)),
                  child: Icon(icon, color: AppColors.onYellow),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
                      Text(text, style: TextStyle(color: palette.textSecondary, fontSize: 13)),
                    ],
                  ),
                ),
                if (badge != null) StatusBadge(label: badge!, color: AppColors.red),
                Icon(Icons.chevron_right_rounded, color: palette.textSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Промокоды: скидка, срок, лимит и галочка «Показать всем».
class PromoCodesScreen extends StatefulWidget {
  const PromoCodesScreen({super.key});

  @override
  State<PromoCodesScreen> createState() => _PromoCodesScreenState();
}

class _PromoCodesScreenState extends State<PromoCodesScreen> {
  List<PromoCode>? _promos;
  Object? _error;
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
      final promos = await AppScope.api(context).promoCodes();
      if (mounted) {
        setState(() {
          _promos = promos;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _edit([PromoCode? promo]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => PromoFormSheet(promo: promo),
    );
    if (saved == true && mounted) await _load();
  }

  Future<void> _update(PromoCode p, Map<String, Object?> data) async {
    try {
      await AppScope.api(context).savePromo(data, id: p.id);
      await _load();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  Future<void> _delete(PromoCode p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr('Удалить {0}?', [p.code])),
        content: Text(tr('Уже сделанные брони со скидкой не изменятся.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr('Отмена'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(tr('Удалить'))),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await AppScope.api(context).deletePromo(p.id);
      await _load();
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final promos = _promos;
    return Scaffold(
      appBar: AppBar(title: Text(tr('Промокоды'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _edit,
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('Новый промокод')),
      ),
      body: _error != null && promos == null
          ? MessageView.error(_error!, onRetry: _load)
          : promos == null
          ? Center(child: CircularProgressIndicator(color: context.palette.ink))
          : RefreshIndicator(
              color: context.palette.ink,
              onRefresh: _load,
              child: ListView(
                padding: EdgeInsets.fromLTRB(16, 4, 16, 96 + MediaQuery.paddingOf(context).bottom),
                children: [
                  Text(
                    tr('Скидка по промокоду складывается со скидкой за уровень бонусов, но вместе не больше 50%.'),
                    style: TextStyle(color: context.palette.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  if (promos.isEmpty)
                    MessageView(
                      icon: Icons.local_offer_outlined,
                      title: tr('Промокодов пока нет'),
                      text: tr('Создайте первый, например WELCOME10 на 10%, и отметьте «Показать всем».'),
                    ),
                  for (final p in promos)
                    _PromoTile(
                      promo: p,
                      onEdit: () => _edit(p),
                      onToggleVisibility: () => _update(p, {'is_public': !p.isPublic}),
                      onDelete: () => _delete(p),
                    ),
                ],
              ),
            ),
    );
  }
}

class _PromoTile extends StatelessWidget {
  const _PromoTile({
    required this.promo,
    required this.onEdit,
    required this.onToggleVisibility,
    required this.onDelete,
  });

  final PromoCode promo;
  final VoidCallback onEdit;
  final VoidCallback onToggleVisibility;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final p = promo;
    final expired = p.validUntil != null && p.validUntil!.isBefore(today());
    return Opacity(
      opacity: p.active ? 1 : 0.6,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: palette.gray, borderRadius: BorderRadius.circular(24)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 72,
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(gradient: BrandHero.gradient, borderRadius: BorderRadius.circular(16)),
              child: Text(
                '−${p.percent}%',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: AppColors.onYellow),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    p.code,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, fontFamily: 'monospace'),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      p.isPublic
                          ? StatusBadge(label: tr('Виден всем'), color: AppColors.yellow, textColor: AppColors.onYellow)
                          : StatusBadge(label: tr('Скрытый'), color: palette.gray2, textColor: palette.ink),
                      if (!p.active) StatusBadge(label: tr('Выключен'), color: palette.gray2, textColor: palette.ink),
                      if (expired) StatusBadge(label: tr('Истёк'), color: AppColors.red),
                      if (p.exhausted) StatusBadge(label: tr('Лимит исчерпан'), color: AppColors.red),
                    ],
                  ),
                  if (p.description != null && p.description!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(p.description!, maxLines: 2, overflow: TextOverflow.ellipsis),
                    ),
                  const SizedBox(height: 2),
                  Text(
                    tr('Применён {0}{1} раз{2}', [
                      p.uses,
                      p.maxUses == null ? '' : ' из ${p.maxUses}',
                      p.validUntil == null ? ' · без срока' : ' · до ${longDate(p.validUntil!)}',
                    ]),
                    style: TextStyle(color: palette.textSecondary, fontSize: 12),
                  ),
                ],
              ),
            ),
            Column(
              children: [
                IconButton(
                  tooltip: p.isPublic ? tr('Скрыть с сайта и из приложения') : tr('Показать всем'),
                  onPressed: onToggleVisibility,
                  icon: Icon(p.isPublic ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                ),
                IconButton(tooltip: tr('Изменить'), onPressed: onEdit, icon: const Icon(Icons.edit_outlined)),
                IconButton(
                  tooltip: tr('Удалить'),
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline_rounded, color: AppColors.red),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Форма промокода. Возвращает true, если сохранили.
class PromoFormSheet extends StatefulWidget {
  const PromoFormSheet({super.key, this.promo});

  final PromoCode? promo;

  @override
  State<PromoFormSheet> createState() => _PromoFormSheetState();
}

class _PromoFormSheetState extends State<PromoFormSheet> {
  final _form = GlobalKey<FormState>();
  late final _code = TextEditingController(text: widget.promo?.code ?? '');
  late final _percent = TextEditingController(text: '${widget.promo?.percent ?? 10}');
  late final _maxUses = TextEditingController(text: widget.promo?.maxUses?.toString() ?? '');
  late final _description = TextEditingController(text: widget.promo?.description ?? '');
  late bool _isPublic = widget.promo?.isPublic ?? false;
  late bool _active = widget.promo?.active ?? true;
  late DateTime? _validUntil = widget.promo?.validUntil;
  bool _saving = false;

  @override
  void dispose() {
    _code.dispose();
    _percent.dispose();
    _maxUses.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = today();
    final picked = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: now.add(const Duration(days: 730)),
      initialDate: _validUntil ?? now.add(const Duration(days: 30)),
      helpText: tr('Действует до'),
    );
    if (picked != null) setState(() => _validUntil = picked);
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await AppScope.api(context).savePromo({
        'code': _code.text.trim().toUpperCase(),
        'percent': int.parse(_percent.text),
        'description': _description.text.trim().isEmpty ? null : _description.text.trim(),
        'is_public': _isPublic,
        'active': _active,
        'valid_until': _validUntil == null ? null : isoDate(_validUntil!),
        'max_uses': _maxUses.text.trim().isEmpty ? null : int.parse(_maxUses.text),
      }, id: widget.promo?.id);
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) showMessage(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.promo == null ? tr('Новый промокод') : tr('Промокод'),
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _code,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(labelText: tr('Код'), hintText: 'SUMMER25'),
                validator: (v) => RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]{2,19}$').hasMatch(v?.trim() ?? '')
                    ? null
                    : tr('Латиница и цифры, 3–20 символов'),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _percent,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: tr('Скидка, %')),
                      validator: (v) {
                        final n = int.tryParse(v ?? '');
                        return n != null && n >= 1 && n <= 90 ? null : tr('От 1 до 90');
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _maxUses,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(labelText: tr('Лимит'), hintText: tr('Без лимита')),
                      validator: (v) =>
                          (v == null || v.trim().isEmpty || (int.tryParse(v) ?? 0) > 0) ? null : tr('Число больше 0'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_outlined),
                title: Text(_validUntil == null ? tr('Без срока') : tr('Действует до {0}', [longDate(_validUntil!)])),
                trailing: _validUntil == null
                    ? TextButton(onPressed: _pickDate, child: Text(tr('Указать')))
                    : IconButton(
                        tooltip: tr('Без срока'),
                        onPressed: () => setState(() => _validUntil = null),
                        icon: const Icon(Icons.close_rounded),
                      ),
                onTap: _pickDate,
              ),
              TextFormField(
                controller: _description,
                maxLength: 200,
                maxLines: 2,
                decoration: InputDecoration(labelText: tr('Описание'), hintText: tr('Скидка на первую поездку')),
              ),
              Material(
                color: palette.yellowSoft,
                borderRadius: BorderRadius.circular(18),
                child: CheckboxListTile(
                  value: _isPublic,
                  onChanged: (v) => setState(() => _isPublic = v ?? false),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  title: Text(tr('Показать промокод всем'), style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(
                    tr(
                      'Появится на главной сайта и в приложении. Без галочки код работает, но знают его только те, кому вы его дали.',
                    ),
                  ),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _active,
                onChanged: (v) => setState(() => _active = v),
                title: Text(tr('Активен')),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(widget.promo == null ? tr('Создать') : tr('Сохранить')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
