import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Small JSON cache for read-only offline viewing (matches, conversations, profile, feed).
/// Never used to pretend a write succeeded.
class LocalCache {
  LocalCache(this._prefs);
  final SharedPreferences _prefs;
  static const _prefix = 'fm_cache:';

  Future<void> put(String key, Object? json) async {
    await _prefs.setString(
      '$_prefix$key',
      jsonEncode({'at': DateTime.now().toIso8601String(), 'v': json}),
    );
  }

  T? get<T>(String key) {
    final s = _prefs.getString('$_prefix$key');
    if (s == null) return null;
    try {
      return (jsonDecode(s) as Map<String, dynamic>)['v'] as T?;
    } catch (_) {
      return null;
    }
  }

  Future<void> clear() async {
    for (final k
        in _prefs.getKeys().where((k) => k.startsWith(_prefix)).toList()) {
      await _prefs.remove(k);
    }
  }

  bool get onboardingSeen => _prefs.getBool('fm_onboarding_seen') ?? false;
  Future<void> setOnboardingSeen() =>
      _prefs.setBool('fm_onboarding_seen', true);
  bool get rememberSession => _prefs.getBool('fm_remember') ?? true;
  Future<void> setRememberSession(bool v) => _prefs.setBool('fm_remember', v);
  bool get reduceMotion => _prefs.getBool('fm_reduce_motion') ?? false;
  Future<void> setReduceMotion(bool v) => _prefs.setBool('fm_reduce_motion', v);
}
