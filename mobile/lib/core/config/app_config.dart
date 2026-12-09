import 'package:flutter/foundation.dart';

/// Environment configuration supplied with `--dart-define`.
///
///   flutter run --dart-define=API_BASE_URL=http://192.168.1.10:3000/api/v1
///
/// Development defaults are only used in debug/profile builds. Release builds must
/// provide API_BASE_URL explicitly so no development URL is baked into production.
abstract final class AppConfig {
  static const String _apiOverride = String.fromEnvironment('API_BASE_URL');
  static const String googleClientId = String.fromEnvironment(
    'GOOGLE_CLIENT_ID',
  );
  static const String googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
  );
  static const bool firebaseEnabled = bool.fromEnvironment('FIREBASE_ENABLED');
  static const bool appleSignInEnabled = bool.fromEnvironment(
    'APPLE_SIGN_IN_ENABLED',
  );

  static bool get isConfigured => _apiOverride.isNotEmpty || !kReleaseMode;

  static String get apiBaseUrl {
    if (_apiOverride.isNotEmpty) return _apiOverride;
    if (kReleaseMode) return '';
    if (kIsWeb) return 'http://localhost:3000/api/v1';
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:3000/api/v1';
    }
    return 'http://localhost:3000/api/v1';
  }

  /// Socket.IO origin derived from the API URL (same host, no /api/v1 suffix).
  static String get socketUrl =>
      apiBaseUrl.replaceFirst(RegExp(r'/api/v1/?$'), '');
}
