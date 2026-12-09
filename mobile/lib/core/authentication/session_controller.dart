import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/models.dart';
import '../networking/api_exception.dart';
import '../providers.dart';

enum SessionStatus { unknown, unauthenticated, authenticated }

@immutable
class SessionState {
  const SessionState({
    this.status = SessionStatus.unknown,
    this.account,
    this.onboardingSeen = false,
    this.verificationDeferred = false,
    this.expired = false,
    this.devVerificationCode,
    this.preferredRole,
  });

  /// Role picked on the registration form; pre-selects the role selection screen.
  final String? preferredRole;

  final SessionStatus status;
  final Account? account;
  final bool onboardingSeen;
  final bool verificationDeferred;
  final bool expired;

  /// Only present in local development when the API has no SMTP configured.
  final String? devVerificationCode;

  bool get isAuthenticated =>
      status == SessionStatus.authenticated && account != null;

  SessionState copyWith({
    SessionStatus? status,
    Account? account,
    bool clearAccount = false,
    bool? onboardingSeen,
    bool? verificationDeferred,
    bool? expired,
    String? devVerificationCode,
    String? preferredRole,
  }) => SessionState(
    status: status ?? this.status,
    account: clearAccount ? null : (account ?? this.account),
    onboardingSeen: onboardingSeen ?? this.onboardingSeen,
    verificationDeferred: verificationDeferred ?? this.verificationDeferred,
    expired: expired ?? this.expired,
    devVerificationCode: devVerificationCode ?? this.devVerificationCode,
    preferredRole: preferredRole ?? this.preferredRole,
  );
}

/// Owns authentication state: session restoration, login/registration, token handling, logout.
class SessionController extends Notifier<SessionState> {
  @override
  SessionState build() {
    final api = ref.read(apiClientProvider);
    api.onTokensRefreshed = (data) {
      final u = data['user'];
      if (u is Map<String, dynamic> &&
          state.status == SessionStatus.authenticated) {
        state = state.copyWith(account: Account.fromJson(u));
      }
    };
    return SessionState(
      onboardingSeen: ref.read(localCacheProvider).onboardingSeen,
    );
  }

  /// Called from the splash screen: checks stored credentials and token validity with the API.
  Future<void> restore() async {
    final api = ref.read(apiClientProvider);
    final ok = await api.refresh();
    if (!ok) {
      state = state.copyWith(
        status: SessionStatus.unauthenticated,
        clearAccount: true,
      );
      return;
    }
    try {
      await reloadAccount();
      state = state.copyWith(status: SessionStatus.authenticated);
    } catch (_) {
      state = state.copyWith(
        status: SessionStatus.unauthenticated,
        clearAccount: true,
      );
    }
  }

  Future<void> reloadAccount() async {
    final data = await ref.read(apiClientProvider).get<Json>('/profiles/me');
    state = state.copyWith(account: Account.fromJson(data['account'] as Json));
  }

  void setAccount(Account a) => state = state.copyWith(account: a);

  Future<void> _accept(Json data, {bool remember = true}) async {
    final t = data['tokens'] as Json;
    await ref
        .read(tokenStorageProvider)
        .saveTokens(
          accessToken: t['accessToken'] as String,
          refreshToken: t['refreshToken'] as String?,
          remember: remember,
        );
    final dev = (data['dev'] as Json?)?['verificationCode'] as String?;
    state = state.copyWith(
      status: SessionStatus.authenticated,
      account: Account.fromJson(data['user'] as Json),
      expired: false,
      devVerificationCode: dev,
    );
  }

  Future<void> login(
    String email,
    String password, {
    bool remember = true,
  }) async {
    final data = await ref
        .read(apiClientProvider)
        .post<Json>(
          '/auth/login',
          data: {'email': email, 'password': password},
        );
    await ref.read(localCacheProvider).setRememberSession(remember);
    await _accept(data, remember: remember);
  }

  Future<void> register({
    required String fullName,
    required String email,
    required String password,
    String? role,
  }) async {
    final data = await ref
        .read(apiClientProvider)
        .post<Json>(
          '/auth/register',
          data: {
            'fullName': fullName,
            'email': email,
            'password': password,
            'acceptTerms': true,
          },
        );
    await _accept(data);
    if (role != null) state = state.copyWith(preferredRole: role);
  }

  Future<void> signInWithGoogle(String idToken) async {
    await _accept(
      await ref
          .read(apiClientProvider)
          .post<Json>('/auth/google', data: {'idToken': idToken}),
    );
  }

  Future<void> signInWithApple(String identityToken, String? fullName) async {
    await _accept(
      await ref
          .read(apiClientProvider)
          .post<Json>(
            '/auth/apple',
            data: {'identityToken': identityToken, 'fullName': ?fullName},
          ),
    );
  }

  /// After a role change the access token's role claim is stale; rotate tokens.
  Future<void> refreshTokens() async {
    await ref.read(apiClientProvider).refresh();
  }

  Future<void> markOnboardingSeen() async {
    await ref.read(localCacheProvider).setOnboardingSeen();
    state = state.copyWith(onboardingSeen: true);
  }

  void deferVerification() =>
      state = state.copyWith(verificationDeferred: true);

  Future<void> logout({bool allDevices = false}) async {
    try {
      await ref
          .read(apiClientProvider)
          .post<dynamic>(allDevices ? '/auth/logout-all' : '/auth/logout');
    } on ApiException catch (_) {
      // Still clear local credentials if the server is unreachable.
    }
    await _clear();
  }

  Future<void> expire() async {
    if (state.status != SessionStatus.authenticated) return;
    await _clear(expired: true);
  }

  Future<void> accountDeleted() => _clear();

  Future<void> _clear({bool expired = false}) async {
    await ref.read(tokenStorageProvider).clear();
    await ref.read(localCacheProvider).clear();
    state = SessionState(
      status: SessionStatus.unauthenticated,
      onboardingSeen: state.onboardingSeen,
      expired: expired,
    );
  }
}

final sessionProvider = NotifierProvider<SessionController, SessionState>(
  SessionController.new,
);

final accountProvider = Provider<Account?>(
  (ref) => ref.watch(sessionProvider).account,
);
