import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../../core/config/app_config.dart';

/// External identity providers. Tokens obtained here are verified by the backend;
/// nothing is trusted client-side. When a provider isn't configured for this build
/// the UI explains what's needed instead of pretending to sign in.
abstract final class SocialAuth {
  static bool get googleAvailable =>
      !kIsWeb && AppConfig.googleServerClientId.isNotEmpty;
  static bool get appleSupportedPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.iOS ||
          defaultTargetPlatform == TargetPlatform.macOS);
  static bool get appleAvailable =>
      appleSupportedPlatform && AppConfig.appleSignInEnabled;

  static bool _googleInit = false;

  /// Returns a Google ID token, or null if the user cancelled.
  static Future<String?> googleIdToken() async {
    final g = GoogleSignIn.instance;
    if (!_googleInit) {
      await g.initialize(
        clientId: AppConfig.googleClientId.isEmpty
            ? null
            : AppConfig.googleClientId,
        serverClientId: AppConfig.googleServerClientId,
      );
      _googleInit = true;
    }
    try {
      final account = await g.authenticate();
      return account.authentication.idToken;
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) return null;
      rethrow;
    }
  }

  static Future<(String token, String? name)?> appleCredential() async {
    try {
      final c = await SignInWithApple.getAppleIDCredential(
        scopes: [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
      );
      final name = [c.givenName, c.familyName].whereType<String>().join(' ');
      return (c.identityToken!, name.isEmpty ? null : name);
    } on SignInWithAppleAuthorizationException catch (e) {
      if (e.code == AuthorizationErrorCode.canceled) return null;
      rethrow;
    }
  }
}
