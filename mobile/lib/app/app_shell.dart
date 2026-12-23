import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/authentication/session_controller.dart';
import '../core/design_system/tokens.dart';
import '../core/design_system/typography.dart';
import '../core/responsive/responsive.dart';
import '../core/widgets/logo.dart';
import '../core/widgets/surfaces.dart';
import '../features/messaging/data/messaging_providers.dart';
import '../features/notifications/data/notifications_providers.dart';
import '../shared/models/models.dart';

class _Dest {
  const _Dest(this.label, this.icon, this.activeIcon);
  final String label;
  final IconData icon, activeIcon;
}

const _dests = [
  _Dest('Discover', Icons.explore_outlined, Icons.explore_rounded),
  _Dest('Community', Icons.dynamic_feed_outlined, Icons.dynamic_feed_rounded),
  _Dest('Matches', Icons.favorite_border_rounded, Icons.favorite_rounded),
  _Dest(
    'Messages',
    Icons.chat_bubble_outline_rounded,
    Icons.chat_bubble_rounded,
  ),
  _Dest('Profile', Icons.person_outline_rounded, Icons.person_rounded),
];

/// Responsive shell: floating bottom bar (phones), NavigationRail (tablets),
/// premium sidebar (desktop web). Tab state is preserved by StatefulShellRoute.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  void _go(int i) {
    HapticFeedback.selectionClick();
    shell.goBranch(i, initialLocation: i == shell.currentIndex);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadMessagesProvider);
    final badges = [0, 0, 0, unread, 0];
    final size = context.screenSize;
    final location = GoRouterState.of(context).uri.path;
    final inChat = RegExp(r'^/messages/.+').hasMatch(location);

    if (size == ScreenSize.compact) {
      return Scaffold(
        extendBody: true,
        body: shell,
        bottomNavigationBar: inChat
            ? null
            : AnimatedNavigationBar(
                index: shell.currentIndex,
                badges: badges,
                onTap: _go,
              ),
      );
    }
    if (size == ScreenSize.medium) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: shell.currentIndex,
              onDestinationSelected: _go,
              labelType: NavigationRailLabelType.all,
              backgroundColor: Colors.white,
              indicatorColor: AppColors.lavender,
              selectedIconTheme: const IconThemeData(color: AppColors.primary),
              selectedLabelTextStyle: AppTypography.caption.copyWith(
                color: AppColors.primary,
                fontWeight: FontWeight.w700,
              ),
              unselectedLabelTextStyle: AppTypography.caption,
              leading: const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: FounderMatchMark(size: 40),
              ),
              destinations: [
                for (var i = 0; i < _dests.length; i++)
                  NavigationRailDestination(
                    icon: Badge(
                      isLabelVisible: badges[i] > 0,
                      label: Text('${badges[i]}'),
                      child: Icon(_dests[i].icon),
                    ),
                    selectedIcon: Icon(_dests[i].activeIcon),
                    label: Text(_dests[i].label),
                  ),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: shell),
          ],
        ),
      );
    }
    return Scaffold(
      body: Row(
        children: [
          _Sidebar(index: shell.currentIndex, badges: badges, onTap: _go),
          const VerticalDivider(width: 1),
          Expanded(child: shell),
        ],
      ),
    );
  }
}

class AnimatedNavigationBar extends StatelessWidget {
  const AnimatedNavigationBar({
    super.key,
    required this.index,
    required this.badges,
    required this.onTap,
  });
  final int index;
  final List<int> badges;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Container(
        height: 68,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(28),
          boxShadow: AppShadows.card,
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: [
            for (var i = 0; i < _dests.length; i++)
              Expanded(
                child: Semantics(
                  selected: i == index,
                  button: true,
                  label:
                      _dests[i].label +
                      (badges[i] > 0 ? ', ${badges[i]} unread' : ''),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: () => onTap(i),
                    child: Center(
                      child: AnimatedContainer(
                        duration: AppDurations.medium,
                        curve: Curves.easeOutCubic,
                        padding: EdgeInsets.symmetric(
                          horizontal: i == index ? 14 : 10,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: i == index
                              ? AppColors.lavender
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Badge(
                          isLabelVisible: badges[i] > 0,
                          label: Text(badges[i] > 99 ? '99+' : '${badges[i]}'),
                          backgroundColor: AppColors.error,
                          child: AnimatedSwitcher(
                            duration: AppDurations.fast,
                            child: Icon(
                              i == index
                                  ? _dests[i].activeIcon
                                  : _dests[i].icon,
                              key: ValueKey(i == index),
                              color: i == index
                                  ? AppColors.primary
                                  : AppColors.textSecondary,
                              size: 24,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Sidebar extends ConsumerWidget {
  const _Sidebar({
    required this.index,
    required this.badges,
    required this.onTap,
  });
  final int index;
  final List<int> badges;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(accountProvider);
    final notifications = ref.watch(unreadNotificationsProvider);
    Widget item(
      IconData icon,
      String label,
      bool active,
      VoidCallback onTap, {
      int badge = 0,
    }) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: active ? AppColors.lavender : Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          hoverColor: AppColors.lavender.withValues(alpha: 0.5),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Icon(
                  icon,
                  color: active ? AppColors.primary : AppColors.textSecondary,
                  size: 22,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    label,
                    style: AppTypography.body.copyWith(
                      color: active ? AppColors.primary : AppColors.textPrimary,
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
                if (badge > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primary,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$badge',
                      style: AppTypography.caption.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    return Container(
      width: 264,
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 6, bottom: 28),
            child: FounderMatchWordmark(size: 36),
          ),
          for (var i = 0; i < _dests.length; i++)
            item(
              i == index ? _dests[i].activeIcon : _dests[i].icon,
              _dests[i].label,
              i == index,
              () => onTap(i),
              badge: badges[i],
            ),
          const Divider(height: 32),
          if (a?.role == UserRole.founder)
            item(
              Icons.auto_awesome_outlined,
              'AI Dashboard',
              false,
              () => context.push('/ai/dashboard'),
            ),
          if (a?.role == UserRole.founder)
            item(
              Icons.record_voice_over_outlined,
              'AI Interview',
              false,
              () => context.push('/ai/interview'),
            ),
          item(
            Icons.forum_outlined,
            'Pitch Assistant',
            false,
            () => context.push('/ai/assistant'),
          ),
          if (a?.role == UserRole.investor)
            item(
              Icons.view_kanban_outlined,
              'Pipeline',
              false,
              () => context.push('/pipeline'),
            ),
          item(
            Icons.event_note_outlined,
            'Meetings',
            false,
            () => context.push('/meetings'),
          ),
          item(
            Icons.notifications_none_rounded,
            'Notifications',
            false,
            () => context.push('/notifications'),
            badge: notifications,
          ),
          item(
            Icons.search_rounded,
            'Search',
            false,
            () => context.push('/search'),
          ),
          const Spacer(),
          if (a != null)
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => context.push('/settings'),
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: Row(
                  children: [
                    AppAvatar(name: a.fullName, url: a.avatarUrl, size: 40),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            a.fullName,
                            style: AppTypography.bodyStrong.copyWith(
                              fontSize: 14,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            a.role?.label ?? '',
                            style: AppTypography.caption,
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.settings_outlined,
                      color: AppColors.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
