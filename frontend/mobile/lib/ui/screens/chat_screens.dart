import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../state/app_scope.dart';
import '../../state/chat_controller.dart';
import '../widgets/common.dart';
import 'auth_screens.dart';

import 'package:hotel_booking/l10n/l10n.dart';

String _when(DateTime? d) {
  if (d == null) return '';
  final now = DateTime.now();
  final sameDay = d.year == now.year && d.month == now.month && d.day == now.day;
  return sameDay ? DateFormat('HH:mm').format(d) : shortDate(d);
}

/// Значок «онлайн/офлайн»: идут ли сообщения по WebSocket.
class _LiveBadge extends StatelessWidget {
  const _LiveBadge({required this.connected});

  final bool connected;

  @override
  Widget build(BuildContext context) => Semantics(
    label: connected
        ? tr('Сообщения приходят мгновенно')
        : tr('Нет соединения, проверяем сообщения раз в несколько секунд'),
    excludeSemantics: true,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: (connected ? AppColors.green : context.palette.textSecondary).withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            connected ? Icons.wifi_rounded : Icons.wifi_off_rounded,
            size: 14,
            color: connected ? AppColors.green : context.palette.textSecondary,
          ),
          const SizedBox(width: 4),
          Text(
            connected ? tr('онлайн') : tr('офлайн'),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: connected ? AppColors.green : context.palette.textSecondary,
            ),
          ),
        ],
      ),
    ),
  );
}

/// Список переписок: гость видит отели, менеджер и админ — гостей своих отелей.
class ChatsScreen extends StatefulWidget {
  const ChatsScreen({super.key});

  @override
  State<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends State<ChatsScreen> {
  Object? _error;
  bool _loading = true;
  Timer? _poll;
  late ChatController _chat;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _chat = AppScope.read(context).chat;
    if (_poll == null) {
      unawaited(_load());
      // Без WebSocket список обновляем раз в 10 с.
      _poll = Timer.periodic(const Duration(seconds: 10), (_) {
        if (!_chat.connected) unawaited(_load(silent: true));
      });
    }
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      await _chat.loadThreads();
      if (mounted) setState(() => _error = null);
    } catch (e) {
      if (mounted && !silent) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr('Сообщения')),
        actions: [
          ListenableBuilder(
            listenable: _chat,
            builder: (context, _) => Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: Center(child: _LiveBadge(connected: _chat.connected)),
            ),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: _chat,
        builder: (context, _) {
          final threads = _chat.threads;
          if (_error != null && threads.isEmpty) return MessageView.error(_error!, onRetry: _load);
          if (_loading && threads.isEmpty) {
            return Center(child: CircularProgressIndicator(color: context.palette.ink));
          }
          if (threads.isEmpty) {
            return MessageView(
              icon: Icons.chat_bubble_outline_rounded,
              title: tr('Переписок пока нет'),
              text: tr('Откройте отель и нажмите «Написать отелю» — менеджер ответит здесь.'),
            );
          }
          return RefreshIndicator(
            onRefresh: _load,
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 120),
              itemCount: threads.length,
              separatorBuilder: (_, _) => const SizedBox(height: 4),
              itemBuilder: (context, i) => _ThreadTile(thread: threads[i]),
            ),
          );
        },
      ),
    );
  }
}

class _ThreadTile extends StatelessWidget {
  const _ThreadTile({required this.thread});

  final ChatThread thread;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Material(
      color: thread.unread > 0 ? palette.yellowSoft : Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ChatScreen(thread: thread))),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: AppColors.yellow,
                child: thread.isGuest
                    ? const Icon(Icons.apartment_rounded, color: AppColors.onYellow)
                    : Text(
                        thread.partner.isEmpty ? '?' : thread.partner[0].toUpperCase(),
                        style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.onYellow, fontSize: 18),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            thread.partner,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                          ),
                        ),
                        Text(
                          _when(thread.lastMessageAt ?? thread.createdAt),
                          style: TextStyle(color: palette.textSecondary, fontSize: 12),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            tr('{0}{1}', [
                              thread.isGuest ? '' : '${thread.hotelName} · ',
                              thread.lastMessage ?? 'Новая переписка',
                            ]),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: palette.textSecondary, fontSize: 14),
                          ),
                        ),
                        if (thread.unread > 0)
                          Container(
                            margin: const EdgeInsetsDirectional.only(start: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(color: AppColors.red, borderRadius: BorderRadius.circular(999)),
                            child: Text(
                              '${thread.unread}',
                              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
                            ),
                          ),
                      ],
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

/// Переписка с отелем (или с гостем — для персонала).
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.thread});

  final ChatThread thread;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  late ChatController _chat;
  Timer? _poll;
  Object? _error;
  int _seen = -1;
  bool _sending = false;

  int get _id => widget.thread.id;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_poll != null) return;
    _chat = AppScope.read(context).chat;
    _chat.addListener(_onChange);
    unawaited(_load());
    // WebSocket доставляет сообщения сам; без него — опрос раз в 4 с.
    _poll = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!_chat.connected) unawaited(_load());
    });
  }

  @override
  void dispose() {
    _poll?.cancel();
    _chat.removeListener(_onChange);
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      await _chat.loadMessages(_id);
      if (mounted && _error != null) setState(() => _error = null);
    } catch (e) {
      if (mounted && _chat.messages(_id).isEmpty) setState(() => _error = e);
    }
  }

  /// Пришло новое сообщение — прокручиваем вниз и отмечаем прочитанным.
  void _onChange() {
    final count = _chat.messages(_id).length;
    if (count == _seen) return;
    _seen = count;
    unawaited(_chat.markRead(_id).catchError((Object _) {}));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        unawaited(
          _scroll.animateTo(
            _scroll.position.maxScrollExtent,
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
          ),
        );
      }
    });
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await _chat.send(_id, text);
      _text.clear();
    } catch (e) {
      if (mounted) showMessage(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final thread = widget.thread;
    final palette = context.palette;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(thread.partner, maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(
              thread.isGuest ? tr('Менеджер отеля') : tr('Гость · {0}', [thread.hotelName]),
              style: TextStyle(fontSize: 13, color: palette.textSecondary, fontWeight: FontWeight.w500),
            ),
          ],
        ),
        actions: [
          ListenableBuilder(
            listenable: _chat,
            builder: (context, _) => Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: Center(child: _LiveBadge(connected: _chat.connected)),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListenableBuilder(
              listenable: _chat,
              builder: (context, _) {
                final messages = _chat.messages(_id);
                if (_error != null) return MessageView.error(_error!, onRetry: _load);
                if (messages.isEmpty) {
                  return MessageView(
                    icon: Icons.waving_hand_outlined,
                    title: tr('Напишите первое сообщение'),
                    text: thread.isGuest
                        ? tr('Спросите про ранний заезд, парковку или трансфер — менеджер ответит здесь.')
                        : tr('Гость ждёт ответа.'),
                  );
                }
                return ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  itemCount: messages.length,
                  itemBuilder: (context, i) {
                    final m = messages[i];
                    return _Bubble(message: m, mine: m.fromGuest == thread.isGuest);
                  },
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: palette.border)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _text,
                      minLines: 1,
                      maxLines: 5,
                      maxLength: 2000,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(hintText: tr('Сообщение…'), counterText: ''),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    tooltip: tr('Отправить'),
                    onPressed: _sending ? null : _send,
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.mine});

  final ChatMessage message;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Align(
      alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
          decoration: BoxDecoration(
            color: mine ? AppColors.yellow : palette.gray,
            borderRadius: BorderRadiusDirectional.only(
              topStart: const Radius.circular(20),
              topEnd: const Radius.circular(20),
              bottomStart: Radius.circular(mine ? 20 : 6),
              bottomEnd: Radius.circular(mine ? 6 : 20),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  message.text,
                  style: TextStyle(fontSize: 15, color: mine ? AppColors.onYellow : palette.ink),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                DateFormat('HH:mm').format(message.createdAt),
                style: TextStyle(
                  fontSize: 11,
                  color: mine ? AppColors.onYellow.withValues(alpha: 0.6) : palette.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Вкладка «Сообщения»: без входа — приглашение войти.
class ChatsTab extends StatelessWidget {
  const ChatsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = AppScope.auth(context);
    if (auth.isAuthenticated) return const ChatsScreen();
    return Scaffold(
      appBar: AppBar(title: Text(tr('Сообщения'))),
      body: MessageView(
        icon: Icons.chat_bubble_outline_rounded,
        title: tr('Переписка с отелями'),
        text: tr('Войдите, чтобы спросить отель про ранний заезд, парковку или трансфер.'),
        action: FilledButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<bool>(builder: (_) => const LoginScreen())),
          child: Text(tr('Войти')),
        ),
      ),
    );
  }
}
