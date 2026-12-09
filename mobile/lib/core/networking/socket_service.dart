import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../authentication/session_controller.dart';
import '../config/app_config.dart';
import '../providers.dart';

class RealtimeEvent {
  const RealtimeEvent(this.name, this.data);
  final String name;
  final dynamic data;
}

/// Authenticated Socket.IO connection with automatic reconnection.
/// The access token is re-read on every (re)connect so rotated tokens are used.
class SocketService {
  SocketService(this._ref);
  final Ref _ref;
  io.Socket? _socket;
  final _events = StreamController<RealtimeEvent>.broadcast();
  final _status = StreamController<bool>.broadcast();
  bool connected = false;

  Stream<RealtimeEvent> get events => _events.stream;
  Stream<bool> get status => _status.stream;

  static const _forwarded = [
    'message:new',
    'message:read',
    'message:delivered',
    'conversation:read',
    'typing',
    'presence',
    'notification:new',
  ];

  void connect() {
    if (_socket != null) return;
    final s = io.io(
      AppConfig.socketUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .enableReconnection()
          .setReconnectionDelay(1000)
          .setReconnectionDelayMax(8000)
          .setAuthFn(
            (cb) => cb({
              'token': _ref.read(tokenStorageProvider).accessToken ?? '',
            }),
          )
          .build(),
    );
    s.onConnect((_) => _setConnected(true));
    s.onDisconnect((_) => _setConnected(false));
    s.onConnectError((err) async {
      _setConnected(false);
      // Token may have expired: refresh, the next reconnect attempt picks up the new token.
      if ('$err'.contains('UNAUTHORIZED')) {
        await _ref.read(apiClientProvider).refresh();
      }
    });
    for (final e in _forwarded) {
      s.on(e, (data) => _events.add(RealtimeEvent(e, data)));
    }
    _socket = s..connect();
  }

  void _setConnected(bool v) {
    connected = v;
    _status.add(v);
  }

  /// Emits with acknowledgement; completes with the server's ack payload or throws on timeout.
  Future<Map<String, dynamic>> emitWithAck(
    String event,
    Map<String, dynamic> data, {
    Duration timeout = const Duration(seconds: 10),
  }) {
    final c = Completer<Map<String, dynamic>>();
    final s = _socket;
    if (s == null || !connected) return Future.error(StateError('offline'));
    s.emitWithAck(
      event,
      data,
      ack: (res) {
        if (!c.isCompleted) c.complete(Map<String, dynamic>.from(res as Map));
      },
    );
    return c.future.timeout(timeout);
  }

  void emit(String event, Map<String, dynamic> data) {
    if (connected) _socket?.emit(event, data);
  }

  void disconnect() {
    _socket?.dispose();
    _socket = null;
    _setConnected(false);
  }
}

final socketServiceProvider = Provider<SocketService>((ref) {
  final svc = SocketService(ref);
  ref.listen(sessionProvider.select((s) => s.isAuthenticated), (prev, authed) {
    authed ? svc.connect() : svc.disconnect();
  }, fireImmediately: true);
  ref.onDispose(svc.disconnect);
  return svc;
});

final realtimeEventsProvider = StreamProvider<RealtimeEvent>(
  (ref) => ref.watch(socketServiceProvider).events,
);
