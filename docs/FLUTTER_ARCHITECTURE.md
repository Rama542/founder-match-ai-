# Flutter architecture

## Layout
```
lib/
  main.dart                   ProviderScope, path URL strategy, bundled fonts
  app/                        app.dart (MaterialApp.router), router.dart (GoRouter + guards), app_shell.dart (responsive nav)
  core/
    config/                   AppConfig (dart-define: API_BASE_URL, GOOGLE_*, FIREBASE_ENABLED…)
    authentication/           SessionController (Riverpod Notifier)
    networking/               ApiClient (Dio), ApiException, SocketService
    notifications/            PushService (FCM, configuration-gated)
    storage/                  TokenStorage (secure storage / web memory), LocalCache (offline read)
    design_system/            tokens, typography, AppTheme
    widgets/                  reusable components (buttons, inputs, surfaces, feedback states, AI widgets, logo)
    responsive/               window size classes, MaxWidth
    utilities/                formatting (₹ lakh/crore), media pickers
  features/<feature>/
    data/                     repositories + providers talking to the API
    presentation/             screens, widgets, controllers
  shared/models/              immutable typed models with fromJson
```
Features: splash, onboarding, authentication, role_selection, founder_profile, investor_profile, discovery, matchmaking, messaging, meetings, ai_assessment, ai_assistant, community, search, notifications, investment_pipeline, startup_comparison, settings.

The spec suggested `data/domain/presentation` with use-cases for every feature. For a project this size I collapsed `domain/usecases` into controllers and repositories to avoid boilerplate. The dependency direction stays the same: `presentation → controller/provider → repository → ApiClient`.

## State management (Riverpod 3)
| Need | Provider type | Example |
|---|---|---|
| Long-lived mutable state | `NotifierProvider` | `sessionProvider`, `discoveryControllerProvider` |
| Per-entity state | `NotifierProvider.family` | `chatControllerProvider(conversationId)`, `feedControllerProvider(feed)` |
| Reads | `FutureProvider(.autoDispose)(.family)` | `matchesProvider`, `assessmentHistoryProvider(id)` |
| Live events | `StreamProvider` | `realtimeEventsProvider`, `connectivityProvider` |
| Services | `Provider` | `apiClientProvider`, `socketServiceProvider` |

Controllers own optimistic updates and rollback (swipes, likes, bookmarks, chat sends).

## Navigation & guards
The `sessionRedirect(SessionState, Uri)` function is pure and unit-tested. It decides:
- splash → onboarding → login for anonymous users
- role → email verification (deferrable) → profile wizard for incomplete accounts
- investor-only (`/pipeline`, `/compare`) and founder-only (`/ai/dashboard`) routes
- return to the original deep link after session restore

`StatefulShellRoute.indexedStack` keeps tab state. `usePathUrlStrategy()` gives clean URLs, so browser refresh and deep links work.

## Token refresh
`ApiClient` intercepts 401s. All concurrent failures await a **single** `refresh()` future, so the refresh token is rotated exactly once. If refresh fails, `SessionController.expire()` clears credentials and the router returns the user to the login screen with a "session expired" message.

## Responsive layouts
| Width | Navigation | Notable layouts |
|---|---|---|
| < 600 | Floating `AnimatedNavigationBar` | full-screen chat, bottom sheets |
| 600–1023 | `NavigationRail` | split-view messaging, Kanban pipeline |
| ≥ 1024 | Premium sidebar | Discover with right-hand "why this match" panel, two-column AI dashboard, split auth layout |

## Performance notes
- `RepaintBoundary` around swipe cards. Only three cards are built at once.
- Cursor-paginated lists for the feed, chat and notifications.
- `cached_network_image` for media.
- `const` widgets where possible.
- Animations respect `MediaQuery.disableAnimations`.

No performance benchmarks are claimed; profile with Flutter DevTools on a target device.
