import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Token persistence strategy:
/// * Mobile: refresh token in the OS keystore/keychain via flutter_secure_storage.
/// * Web: the refresh token lives in an HttpOnly cookie set by the API and is never
///   readable by Dart/JS. Only the short-lived access token is kept, in memory.
class TokenStorage {
  TokenStorage() : _secure = const FlutterSecureStorage();

  final FlutterSecureStorage _secure;
  static const _refreshKey = 'fm_refresh_token';
  static const _rememberKey = 'fm_remember_session';

  String? accessToken;
  String?
  _sessionRefresh; // used when "remember session" is off (not persisted)

  Future<String?> readRefreshToken() async {
    if (kIsWeb) return null;
    return _sessionRefresh ?? await _secure.read(key: _refreshKey);
  }

  Future<void> saveTokens({
    required String accessToken,
    String? refreshToken,
    bool remember = true,
  }) async {
    this.accessToken = accessToken;
    if (kIsWeb || refreshToken == null) return;
    if (remember) {
      _sessionRefresh = null;
      await _secure.write(key: _refreshKey, value: refreshToken);
      await _secure.write(key: _rememberKey, value: '1');
    } else {
      _sessionRefresh = refreshToken;
      await _secure.delete(key: _refreshKey);
    }
  }

  Future<void> clear() async {
    accessToken = null;
    _sessionRefresh = null;
    if (!kIsWeb) await _secure.delete(key: _refreshKey);
  }
}
