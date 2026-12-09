import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/authentication/session_controller.dart';
import '../../../core/networking/api_exception.dart';
import '../../../core/networking/socket_service.dart';
import '../../../core/providers.dart';
import '../../../shared/models/models.dart';

/// Conversation list. Refreshes on new messages / reads; cached for offline viewing.
final conversationsProvider = FutureProvider<List<ConversationSummary>>((
  ref,
) async {
  ref.watch(
    realtimeEventsProvider.select((e) {
      final n = e.value?.name;
      return (n == 'message:new' || n == 'conversation:read') ? e.value : null;
    }),
  );
  final cache = ref.read(localCacheProvider);
  try {
    final list = await ref
        .watch(apiClientProvider)
        .get<List<dynamic>>('/conversations');
    await cache.put('conversations', list);
    return list.map((e) => ConversationSummary(e as Json)).toList();
  } catch (e) {
    final cached = cache.get<List<dynamic>>('conversations');
    if (cached != null) {
      return cached.map((e) => ConversationSummary(e as Json)).toList();
    }
    rethrow;
  }
});

/// Total unread messages for the navigation badge.
final unreadMessagesProvider = Provider<int>((ref) {
  final list = ref.watch(conversationsProvider).value ?? const [];
  return list.fold(0, (a, c) => a + c.unreadCount);
});

@immutable
class ChatState {
  const ChatState({
    this.messages = const [],
    this.loading = true,
    this.error,
    this.nextCursor,
    this.loadingMore = false,
    this.otherTyping = false,
    this.matchActive = true,
  });
  final List<ChatMessage> messages; // newest first
  final bool loading;
  final Object? error;
  final String? nextCursor;
  final bool loadingMore;
  final bool otherTyping;
  final bool matchActive;

  ChatState copyWith({
    List<ChatMessage>? messages,
    bool? loading,
    Object? error,
    bool clearError = false,
    String? nextCursor,
    bool clearCursor = false,
    bool? loadingMore,
    bool? otherTyping,
    bool? matchActive,
  }) => ChatState(
    messages: messages ?? this.messages,
    loading: loading ?? this.loading,
    error: clearError ? null : (error ?? this.error),
    nextCursor: clearCursor ? null : (nextCursor ?? this.nextCursor),
    loadingMore: loadingMore ?? this.loadingMore,
    otherTyping: otherTyping ?? this.otherTyping,
    matchActive: matchActive ?? this.matchActive,
  );
}

/// Per-conversation chat state with optimistic sends, server acknowledgement,
/// idempotent retries (client-generated ids), typing indicators and read receipts.
class ChatController extends Notifier<ChatState> {
  ChatController(this.conversationId);
  final String conversationId;
  static const _uuid = Uuid();
  Timer? _typingTimer;

  @override
  ChatState build() {
    ref.listen(realtimeEventsProvider, (_, next) => _onEvent(next.value));
    ref.onDispose(() => _typingTimer?.cancel());
    Future.microtask(load);
    return const ChatState();
  }

  String get _me => ref.read(accountProvider)!.id;

  Future<void> load() async {
    try {
      final r = await ref
          .read(apiClientProvider)
          .get<Json>(
            '/conversations/$conversationId/messages',
            query: {'limit': 30},
          );
      final items = (r['items'] as List)
          .map((e) => ChatMessage.fromJson(e as Json))
          .toList();
      // Keep unsent local messages (e.g. failed) on reload.
      final pending = state.messages
          .where((m) => m.sendState != SendState.sent)
          .toList();
      state = state.copyWith(
        messages: [...pending, ...items],
        loading: false,
        nextCursor: r['nextCursor'] as String?,
        clearCursor: r['nextCursor'] == null,
        matchActive: r['matchStatus'] == 'ACTIVE',
        clearError: true,
      );
      markRead();
    } catch (e) {
      state = state.copyWith(loading: false, error: e);
    }
  }

  Future<void> loadMore() async {
    if (state.nextCursor == null || state.loadingMore) return;
    state = state.copyWith(loadingMore: true);
    try {
      final r = await ref
          .read(apiClientProvider)
          .get<Json>(
            '/conversations/$conversationId/messages',
            query: {'limit': 30, 'before': state.nextCursor},
          );
      final items = (r['items'] as List)
          .map((e) => ChatMessage.fromJson(e as Json))
          .toList();
      state = state.copyWith(
        messages: [...state.messages, ...items],
        nextCursor: r['nextCursor'] as String?,
        clearCursor: r['nextCursor'] == null,
        loadingMore: false,
      );
    } catch (_) {
      state = state.copyWith(loadingMore: false);
    }
  }

  void _onEvent(RealtimeEvent? e) {
    if (e == null) return;
    final data = e.data;
    if (data is! Map || data['conversationId'] != conversationId) return;
    switch (e.name) {
      case 'message:new':
        final m = ChatMessage.fromJson(Map<String, dynamic>.from(data));
        _upsert(m);
        if (m.senderId != _me) {
          state = state.copyWith(otherTyping: false);
          markRead();
        }
      case 'typing':
        if (data['userId'] != _me) {
          state = state.copyWith(otherTyping: data['isTyping'] == true);
        }
      case 'message:read':
        final at = DateTime.parse(data['readAt'] as String).toLocal();
        state = state.copyWith(
          messages: [
            for (final m in state.messages)
              m.senderId == _me &&
                      m.readAt == null &&
                      m.sendState == SendState.sent
                  ? m.copyWith(readAt: at, deliveredAt: at)
                  : m,
          ],
        );
      case 'message:delivered':
        final at = DateTime.parse(data['deliveredAt'] as String).toLocal();
        state = state.copyWith(
          messages: [
            for (final m in state.messages)
              m.id == data['id'] ? m.copyWith(deliveredAt: at) : m,
          ],
        );
    }
  }

  void _upsert(ChatMessage m) {
    final idx = state.messages.indexWhere(
      (x) =>
          x.clientId == m.clientId && x.senderId == m.senderId || x.id == m.id,
    );
    final list = [...state.messages];
    if (idx >= 0) {
      list[idx] = m;
    } else {
      list.insert(0, m);
    }
    state = state.copyWith(messages: list);
  }

  /// Optimistically shows the message, sends it via the socket (ack) with REST fallback.
  Future<void> send(
    String body, {
    List<Attachment> attachments = const [],
  }) async {
    final clientId = _uuid.v4();
    final local = ChatMessage(
      id: 'local-$clientId',
      conversationId: conversationId,
      senderId: _me,
      clientId: clientId,
      body: body,
      createdAt: DateTime.now(),
      attachments: attachments,
      sendState: SendState.sending,
      localAttachmentIds: attachments
          .map((a) => a.raw['uploadId'] as String? ?? a.id)
          .toList(),
    );
    state = state.copyWith(messages: [local, ...state.messages]);
    await _deliver(local);
  }

  Future<void> retry(ChatMessage m) async {
    _upsert(m.copyWith(sendState: SendState.sending));
    await _deliver(m);
  }

  Future<void> _deliver(ChatMessage m) async {
    final payload = {
      'conversationId': conversationId,
      'clientId': m.clientId,
      'body': m.body,
      if (m.localAttachmentIds.isNotEmpty)
        'attachmentUploadIds': m.localAttachmentIds,
    };
    final socket = ref.read(socketServiceProvider);
    try {
      Json saved;
      if (socket.connected) {
        final ack = await socket.emitWithAck('message:send', payload);
        if (ack['ok'] != true) {
          final err = ack['error'] as Map?;
          throw ApiException(
            err?['code']?.toString() ?? 'ERROR',
            err?['message']?.toString() ?? 'Message failed',
          );
        }
        saved = Map<String, dynamic>.from(ack['message'] as Map);
      } else {
        // Same clientId → the server de-duplicates if the socket send actually succeeded earlier.
        saved = await ref
            .read(apiClientProvider)
            .post<Json>(
              '/conversations/$conversationId/messages',
              data: payload..remove('conversationId'),
            );
      }
      _upsert(ChatMessage.fromJson(saved));
    } catch (e) {
      _upsert(m.copyWith(sendState: SendState.failed));
      if (e is ApiException &&
          (e.code == 'NOT_CONNECTED' || e.code == 'BLOCKED')) {
        state = state.copyWith(matchActive: false);
      }
    }
  }

  void typing(bool isTyping) {
    ref.read(socketServiceProvider).emit('typing', {
      'conversationId': conversationId,
      'isTyping': isTyping,
    });
    _typingTimer?.cancel();
    if (isTyping) {
      _typingTimer = Timer(const Duration(seconds: 4), () => typing(false));
    }
  }

  Future<void> markRead() async {
    try {
      await ref
          .read(apiClientProvider)
          .post<dynamic>('/conversations/$conversationId/read');
      ref.invalidate(conversationsProvider);
    } catch (_) {}
  }
}

final chatControllerProvider = NotifierProvider.autoDispose
    .family<ChatController, ChatState, String>(ChatController.new);
