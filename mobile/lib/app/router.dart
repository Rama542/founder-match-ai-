import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/authentication/session_controller.dart';
import '../core/responsive/responsive.dart';
import '../core/widgets/feedback.dart';
import '../features/ai_assessment/presentation/ai_dashboard_screen.dart';
import '../features/ai_assistant/presentation/assistant_screen.dart';
import '../features/ai_interview/presentation/interview_screens.dart';
import '../features/authentication/presentation/login_screen.dart';
import '../features/authentication/presentation/password_reset_screens.dart';
import '../features/authentication/presentation/register_screen.dart';
import '../features/authentication/presentation/verify_email_screen.dart';
import '../features/community/presentation/community_screen.dart';
import '../features/discovery/presentation/discover_screen.dart';
import '../features/founder_profile/presentation/founder_wizard_screen.dart';
import '../features/investment_pipeline/presentation/pipeline_screen.dart';
import '../features/investor_profile/presentation/investor_wizard_screen.dart';
import '../features/matchmaking/presentation/matches_screen.dart';
import '../features/matchmaking/presentation/profile_detail_screen.dart';
import '../features/meetings/presentation/meetings_screen.dart';
import '../features/messaging/presentation/chat_screen.dart';
import '../features/messaging/presentation/conversations_screen.dart';
import '../features/notifications/presentation/notifications_screen.dart';
import '../features/onboarding/presentation/onboarding_screen.dart';
import '../features/role_selection/presentation/role_selection_screen.dart';
import '../features/search/presentation/search_screen.dart';
import '../features/settings/presentation/my_profile_screen.dart';
import '../features/settings/presentation/settings_screens.dart';
import '../features/splash/presentation/splash_screen.dart';
import '../features/startup_comparison/presentation/comparison_screen.dart';
import '../shared/models/models.dart';
import 'app_shell.dart';

final rootNavigatorKey = GlobalKey<NavigatorState>();

/// Bridges Riverpod session state to GoRouter's refreshListenable.
class _SessionListenable extends ChangeNotifier {
  _SessionListenable(Ref ref) {
    ref.listen(sessionProvider, (_, _) => notifyListeners());
  }
}

const _publicRoutes = {
  '/login',
  '/register',
  '/forgot-password',
  '/reset-password',
  '/onboarding',
  '/legal/terms',
  '/legal/privacy',
};
const _setupRoutes = {
  '/role',
  '/verify-email',
  '/setup/founder',
  '/setup/investor',
  '/setup/mentor',
};

/// Pure redirect logic (unit-tested): decides where a user may be based on real session state.
String? sessionRedirect(SessionState s, Uri uri) {
  final path = uri.path;
  final editing = uri.queryParameters['edit'] == '1';
  if (s.status == SessionStatus.unknown) {
    return path == '/splash'
        ? null
        : '/splash?from=${Uri.encodeComponent(uri.toString())}';
  }
  if (!s.isAuthenticated) {
    if (_publicRoutes.contains(path)) return null;
    return s.onboardingSeen ? '/login' : '/onboarding';
  }
  final a = s.account!;
  if (a.role == null) return path == '/role' ? null : '/role';
  if (!a.emailVerified && !s.verificationDeferred) {
    return path == '/verify-email' ? null : '/verify-email';
  }
  if (!a.profileCompleted) {
    final target = switch (a.role!) {
      UserRole.founder => '/setup/founder',
      UserRole.investor => '/setup/investor',
      _ => '/setup/mentor',
    };
    return path == target ? null : target;
  }
  // Role guards.
  if ((path.startsWith('/pipeline') || path.startsWith('/compare')) &&
      a.role != UserRole.investor) {
    return '/discover';
  }
  if ((path == '/ai/dashboard' || path.startsWith('/ai/interview')) &&
      a.role != UserRole.founder) {
    return '/discover';
  }
  if (path == '/splash' || _publicRoutes.contains(path) || path == '/role') {
    if (path.startsWith('/legal')) return null;
    final from = uri.queryParameters['from'];
    return (from != null && from.startsWith('/') && !from.startsWith('/splash'))
        ? from
        : '/discover';
  }
  if (_setupRoutes.contains(path) && !editing && path != '/verify-email') {
    return '/discover';
  }
  return null;
}

final routerProvider = Provider<GoRouter>((ref) {
  final listenable = _SessionListenable(ref);
  ref.onDispose(listenable.dispose);
  return GoRouter(
    navigatorKey: rootNavigatorKey,
    initialLocation: '/splash',
    refreshListenable: listenable,
    redirect: (context, state) =>
        sessionRedirect(ref.read(sessionProvider), state.uri),
    errorBuilder: (context, state) => Scaffold(
      appBar: AppBar(),
      body: AppNotFoundState(message: 'There is no page at ${state.uri.path}.'),
    ),
    routes: [
      GoRoute(path: '/splash', builder: (_, _) => const SplashScreen()),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingScreen()),
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      GoRoute(path: '/register', builder: (_, _) => const RegisterScreen()),
      GoRoute(
        path: '/forgot-password',
        builder: (_, _) => const ForgotPasswordScreen(),
      ),
      GoRoute(
        path: '/reset-password',
        builder: (_, s) =>
            ResetPasswordScreen(token: s.uri.queryParameters['token']),
      ),
      GoRoute(
        path: '/verify-email',
        builder: (_, _) => const VerifyEmailScreen(),
      ),
      GoRoute(
        path: '/legal/terms',
        builder: (_, _) => const LegalScreen(privacy: false),
      ),
      GoRoute(
        path: '/legal/privacy',
        builder: (_, _) => const LegalScreen(privacy: true),
      ),
      GoRoute(path: '/role', builder: (_, _) => const RoleSelectionScreen()),
      GoRoute(
        path: '/setup/founder',
        builder: (_, s) =>
            FounderWizardScreen(editing: s.uri.queryParameters['edit'] == '1'),
      ),
      GoRoute(
        path: '/setup/investor',
        builder: (_, s) =>
            InvestorWizardScreen(editing: s.uri.queryParameters['edit'] == '1'),
      ),
      GoRoute(
        path: '/setup/mentor',
        builder: (_, _) => const MentorSetupScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/discover',
                builder: (_, _) => const DiscoverScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/community',
                builder: (_, _) => const CommunityScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/matches',
                builder: (_, s) => MatchesScreen(
                  initialTab: s.uri.queryParameters['tab'] == 'requests'
                      ? 1
                      : 0,
                ),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/messages',
                builder: (_, _) => const ConversationsScreen(),
                routes: [
                  GoRoute(
                    path: ':id',
                    builder: (context, s) {
                      final id = s.pathParameters['id']!;
                      return context.isCompact
                          ? ChatScreen(conversationId: id)
                          : ConversationsScreen(selectedId: id);
                    },
                  ),
                ],
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(path: '/me', builder: (_, _) => const MyProfileScreen()),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/profile/:id',
        builder: (_, s) => ProfileDetailScreen(userId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/community/posts/:id',
        builder: (_, s) => PostDetailScreen(postId: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/notifications',
        builder: (_, _) => const NotificationsScreen(),
      ),
      GoRoute(path: '/search', builder: (_, _) => const SearchScreen()),
      GoRoute(path: '/meetings', builder: (_, _) => const MeetingsScreen()),
      GoRoute(
        path: '/ai/dashboard',
        builder: (_, _) => const AIDashboardScreen(),
      ),
      GoRoute(
        path: '/ai/interview',
        builder: (_, _) => const InterviewHomeScreen(),
      ),
      GoRoute(
        path: '/ai/interview/:id',
        builder: (_, s) => InterviewScreen(id: s.pathParameters['id']!),
      ),
      GoRoute(
        path: '/ai/assistant',
        builder: (_, _) => const AssistantScreen(),
      ),
      GoRoute(
        path: '/ai/assessments/:id',
        builder: (_, s) => AssessmentDetailScreen(id: s.pathParameters['id']!),
      ),
      GoRoute(path: '/pipeline', builder: (_, _) => const PipelineScreen()),
      GoRoute(
        path: '/compare',
        builder: (_, s) =>
            ComparisonScreen(ids: s.uri.queryParameters['ids'] ?? ''),
      ),
      GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
      GoRoute(
        path: '/settings/account',
        builder: (_, _) => const AccountSettingsScreen(),
      ),
      GoRoute(
        path: '/settings/password',
        builder: (_, _) => const ChangePasswordScreen(),
      ),
      GoRoute(
        path: '/settings/auth-methods',
        builder: (_, _) => const AuthMethodsScreen(),
      ),
      GoRoute(
        path: '/settings/sessions',
        builder: (_, _) => const SessionsScreen(),
      ),
      GoRoute(
        path: '/settings/notifications',
        builder: (_, _) => const NotificationPrefsScreen(),
      ),
      GoRoute(
        path: '/settings/privacy',
        builder: (_, _) => const PrivacySettingsScreen(),
      ),
      GoRoute(
        path: '/settings/blocked',
        builder: (_, _) => const BlockedUsersScreen(),
      ),
      GoRoute(
        path: '/settings/delete',
        builder: (_, _) => const DeleteAccountScreen(),
      ),
      GoRoute(path: '/settings/help', builder: (_, _) => const HelpScreen()),
    ],
  );
});
