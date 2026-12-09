import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../authentication/session_controller.dart';
import '../config/app_config.dart';
import '../providers.dart';

/// Firebase Cloud Messaging integration. Only active when the build is configured
/// (`--dart-define=FIREBASE_ENABLED=true` plus google-services.json / GoogleService-Info.plist).
/// Without it, in-app notifications (Socket.IO + notification centre) keep working.
class PushService {
  PushService(this._ref);
  final Ref _ref;
  bool _ready = false;

  Future<void> init(GoRouter router) async {
    if (!AppConfig.firebaseEnabled || kIsWeb) return;
    try {
      await Firebase.initializeApp();
      final fm = FirebaseMessaging.instance;
      await fm
          .requestPermission(); // Android 13+ / iOS runtime permission prompt.
      FirebaseMessaging.onMessageOpenedApp.listen((m) => _open(router, m));
      final initial = await fm.getInitialMessage();
      if (initial != null) _open(router, initial);
      // register() + onRegistered deliver the initial token and every refresh.
      fm.onRegistered.listen(_register);
      _ready = true;
      _ref.listen(sessionProvider.select((s) => s.isAuthenticated), (
        _,
        authed,
      ) async {
        if (authed) await fm.register();
      }, fireImmediately: true);
    } catch (e) {
      debugPrint('Push notifications unavailable: $e');
    }
  }

  void _open(GoRouter router, RemoteMessage m) {
    final route = m.data['route'] as String?;
    if (route != null && route.startsWith('/')) router.push(route);
  }

  Future<void> _register(String token) async {
    if (!_ready || !_ref.read(sessionProvider).isAuthenticated) return;
    try {
      await _ref
          .read(apiClientProvider)
          .post<dynamic>(
            '/notifications/device-tokens',
            data: {
              'token': token,
              'platform': defaultTargetPlatform == TargetPlatform.iOS
                  ? 'ios'
                  : 'android',
            },
          );
    } catch (_) {}
  }
}

final pushServiceProvider = Provider((ref) => PushService(ref));
