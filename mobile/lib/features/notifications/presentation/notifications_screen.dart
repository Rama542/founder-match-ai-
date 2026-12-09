import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/providers.dart';
import '../../../core/responsive/responsive.dart';
import '../../../core/utilities/format.dart';
import '../../../core/widgets/feedback.dart';
import '../data/notifications_providers.dart';

class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  static const _icons = {
    'MATCH': Icons.favorite_rounded,
    'CONNECTION_REQUEST': Icons.person_add_alt_1_rounded,
    'MESSAGE': Icons.chat_bubble_rounded,
    'ASSESSMENT_COMPLETE': Icons.auto_awesome_rounded,
    'MEETING_REQUEST': Icons.event_rounded,
    'MEETING_UPDATE': Icons.event_available_rounded,
    'MEETING_REMINDER': Icons.alarm_rounded,
    'POST_LIKE': Icons.thumb_up_alt_rounded,
    'POST_COMMENT': Icons.mode_comment_rounded,
    'NEW_FOLLOWER': Icons.group_add_rounded,
    'VERIFICATION_UPDATE': Icons.verified_rounded,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(notificationsProvider);
    Future<void> readAll() async {
      await ref
          .read(apiClientProvider)
          .post<dynamic>('/notifications/read-all');
      ref.read(unreadNotificationsProvider.notifier).clear();
      ref.invalidate(notificationsProvider);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          TextButton(onPressed: readAll, child: const Text('Mark all as read')),
          IconButton(
            tooltip: 'Notification settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push('/settings/notifications'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(notificationsProvider.future),
        child: AsyncView<NotificationsPage>(
          value: v,
          onRetry: () => ref.invalidate(notificationsProvider),
          data: (page) => page.items.isEmpty
              ? ListView(
                  children: const [
                    SizedBox(
                      height: 420,
                      child: AppEmptyState(
                        icon: Icons.notifications_none_rounded,
                        title: 'You’re all caught up',
                        message:
                            'Matches, messages and meeting updates will appear here.',
                      ),
                    ),
                  ],
                )
              : MaxWidth(
                  child: ListView.separated(
                    padding: EdgeInsets.symmetric(
                      horizontal: context.hPad,
                      vertical: 12,
                    ),
                    itemCount: page.items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (_, i) {
                      final n = page.items[i];
                      return Material(
                        color: n.read ? AppColors.surface : AppColors.lavender,
                        borderRadius: BorderRadius.circular(20),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: () async {
                            if (!n.read) {
                              await ref
                                  .read(apiClientProvider)
                                  .post<dynamic>('/notifications/${n.id}/read');
                              ref
                                  .read(unreadNotificationsProvider.notifier)
                                  .refresh();
                              ref.invalidate(notificationsProvider);
                            }
                            final route = n.route;
                            if (route != null && context.mounted) {
                              context.push(route);
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    gradient: n.read ? null : primaryGradient,
                                    color: n.read ? AppColors.lavender : null,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    _icons[n.type] ??
                                        Icons.notifications_rounded,
                                    size: 20,
                                    color: n.read
                                        ? AppColors.primary
                                        : Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        n.title,
                                        style: AppTypography.bodyStrong
                                            .copyWith(fontSize: 14),
                                      ),
                                      Text(
                                        n.body,
                                        style: AppTypography.secondary,
                                      ),
                                    ],
                                  ),
                                ),
                                Text(
                                  Fmt.relative(n.createdAt),
                                  style: AppTypography.caption,
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ),
    );
  }
}
