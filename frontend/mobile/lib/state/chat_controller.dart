import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../data/api_client.dart';
import '../data/models.dart';

/// Чат гостя с отелем: одно WebSocket-подключение на приложение.
///
/// Новые сообщения приходят по сокету сразу и складываются в [messages]; если сокет
/// недоступен (нет сети, сервер старый) — экраны опрашивают REST раз в несколько секунд.
class ChatController extends ChangeNotifier {
  ChatController(this.api, {this.connectSocket = true});

  final ApiClient api;

  /// В тестах сокет не нужен: всё идёт через REST.
  final bool connectSocket;

  List<ChatThread> threads = const [];
  final Map<int, List<ChatMessage>> _messages = {};
  int unread = 0;
  bool connected = false;

  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _sub;
  Timer? _retry;
  Timer? _ping;
  int _attempt = 0;
  bool _active = false;

  List<ChatMessage> messages(int threadId) => _messages[threadId] ?? const [];

  /// Начать работу после входа: сокет + счётчик непрочитанных.
  void start() {
    if (_active) return;
    _active = true;
    unawaited(refreshUnread());
    if (connectSocket) unawaited(_connect());
  }

  /// Выход из аккаунта: закрыть сокет и забыть переписки.
  void stop() {
    _active = false;
    _retry?.cancel();
    _closeSocket();
    threads = const [];
    _messages.clear();
    unread = 0;
    notifyListeners();
  }

  Future<void> _connect() async {
    final uri = await api.chatSocketUri();
    if (uri == null || !_active) return;
    try {
      final channel = WebSocketChannel.connect(uri);
      _channel = channel;
      await channel.ready;
      _attempt = 0;
      connected = true;
      notifyListeners();
      _ping = Timer.periodic(const Duration(seconds: 25), (_) => _send({'type': 'ping'}));
      _sub = channel.stream.listen(_onEvent, onDone: () => _onClosed(channel.closeCode), onError: (_) {});
    } catch (_) {
      _onClosed(null);
    }
  }

  Future<void> _onClosed(int? code) async {
    _closeSocket();
    if (connected) {
      connected = false;
      notifyListeners();
    }
    if (!_active) return;
    // 4401 — токен истёк: обновляем пару и подключаемся снова.
    if (code == 4401 && !await api.refreshTokens()) return;
    _attempt += 1;
    final delay = Duration(milliseconds: (1000 * (1 << _attempt)).clamp(1000, 15000));
    _retry = Timer(delay, () => unawaited(_connect()));
  }

  void _closeSocket() {
    _ping?.cancel();
    unawaited(_sub?.cancel());
    _sub = null;
    unawaited(_channel?.sink.close());
    _channel = null;
  }

  bool _send(Map<String, Object?> payload) {
    final channel = _channel;
    if (channel == null || !connected) return false;
    channel.sink.add(jsonEncode(payload));
    return true;
  }

  void _onEvent(dynamic raw) {
    final Map<String, dynamic> event;
    try {
      event = jsonDecode(raw as String) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    switch (event['type']) {
      case 'message':
        final message = ChatMessage.fromJson(event['message'] as Map<String, dynamic>);
        _upsertThread(ChatThread.fromJson(event['thread'] as Map<String, dynamic>));
        _merge(message.threadId, [message]);
        unawaited(refreshUnread());
      case 'read':
        _upsertThread(ChatThread.fromJson(event['thread'] as Map<String, dynamic>));
        unawaited(refreshUnread());
    }
  }

  void _upsertThread(ChatThread thread) {
    threads = [thread, ...threads.where((t) => t.id != thread.id)];
    notifyListeners();
  }

  void _merge(int threadId, List<ChatMessage> incoming) {
    if (incoming.isEmpty) return;
    final byId = {for (final m in messages(threadId)) m.id: m, for (final m in incoming) m.id: m};
    _messages[threadId] = byId.values.toList()..sort((a, b) => a.id.compareTo(b.id));
    notifyListeners();
  }

  Future<void> refreshUnread() async {
    try {
      final value = await api.chatUnread();
      if (value != unread) {
        unread = value;
        notifyListeners();
      }
    } catch (_) {
      // Счётчик не критичен — обновим в следующий раз.
    }
  }

  Future<void> loadThreads() async {
    threads = await api.chats();
    notifyListeners();
  }

  /// Догрузить сообщения после последнего известного (или все при первом открытии).
  Future<void> loadMessages(int threadId) async {
    final known = messages(threadId);
    final fresh = await api.chatMessages(threadId, afterId: known.isEmpty ? 0 : known.last.id);
    if (known.isEmpty && fresh.isEmpty) {
      _messages[threadId] = [];
      notifyListeners();
    }
    _merge(threadId, fresh);
  }

  Future<void> send(int threadId, String text) async {
    if (_send({'type': 'send', 'thread_id': threadId, 'text': text})) return;
    final message = await api.sendChatMessage(threadId, text);
    _merge(threadId, [message]);
    unawaited(loadThreads().catchError((Object _) {}));
  }

  Future<void> markRead(int threadId) async {
    if (!_send({'type': 'read', 'thread_id': threadId})) {
      await api.markChatRead(threadId);
      await loadThreads();
      await refreshUnread();
    }
  }

  Future<ChatThread> startWithHotel(int hotelId) async {
    final thread = await api.startChat(hotelId);
    _upsertThread(thread);
    return thread;
  }

  @override
  void dispose() {
    _active = false;
    _retry?.cancel();
    _closeSocket();
    super.dispose();
  }
}
