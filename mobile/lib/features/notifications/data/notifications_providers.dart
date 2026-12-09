import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/authentication/session_controller.dart';
import '../../../core/networking/socket_service.dart';
import '../../../core/providers.dart';
import '../../../shared/models/models.dart';

/// Unread notification count, refreshed on demand and incremented live by socket events.
class UnreadNotifications extends Notifier<int> {
  @override
  int build() {
    final authed = ref.watch(sessionProvider.select((s) => s.isAuthenticated));
    if (!authed) return 0;
    ref.listen(realtimeEventsProvider, (_, next) {
      final e = next.value;
      if (e?.name == 'notification:new') state = state + 1;
    });
    Future.microtask(refresh);
    return 0;
  }

  Future<void> refresh() async {
    try {
      final r = await ref
          .read(apiClientProvider)
          .get<Json>('/notifications/unread-count');
      state = r['count'] as int;
    } catch (_) {}
  }

  void clear() => state = 0;
}

final unreadNotificationsProvider = NotifierProvider<UnreadNotifications, int>(
  UnreadNotifications.new,
);

class NotificationsPage {
  const NotificationsPage(this.items, this.nextCursor);
  final List<AppNotification> items;
  final String? nextCursor;
}

final notificationsProvider = FutureProvider.autoDispose<NotificationsPage>((
  ref,
) async {
  // Re-fetch when a new notification arrives.
  ref.watch(
    realtimeEventsProvider.select(
      (e) => e.value?.name == 'notification:new' ? e.value : null,
    ),
  );
  final r = await ref
      .watch(apiClientProvider)
      .get<Json>('/notifications', query: {'limit': 30});
  return NotificationsPage(
    (r['items'] as List).map((e) => AppNotification(e as Json)).toList(),
    r['nextCursor'] as String?,
  );
});
