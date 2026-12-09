import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/providers.dart';
import '../../../core/responsive/responsive.dart';
import '../../../core/utilities/format.dart';
import '../../../core/widgets/buttons.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/inputs.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../shared/models/models.dart';
import 'matches_providers.dart';
import 'safety_actions.dart';

class MatchesScreen extends ConsumerStatefulWidget {
  const MatchesScreen({super.key, this.initialTab = 0});
  final int initialTab;
  @override
  ConsumerState<MatchesScreen> createState() => _MatchesScreenState();
}

class _MatchesScreenState extends ConsumerState<MatchesScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final online = ref.watch(connectivityProvider).value ?? true;
    return DefaultTabController(
      length: 3,
      initialIndex: widget.initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: Text('Matches', style: AppTypography.pageTitle),
          actions: [
            IconButton(
              tooltip: 'Meetings',
              icon: const Icon(Icons.event_note_rounded),
              onPressed: () => context.push('/meetings'),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Matches'),
              Tab(text: 'Requests'),
              Tab(text: 'Shortlist'),
            ],
          ),
        ),
        body: Column(
          children: [
            if (!online) const OfflineBanner(),
            Expanded(
              child: TabBarView(
                children: [_matchesTab(), _requestsTab(), _shortlistTab()],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _matchesTab() {
    final m = ref.watch(matchesProvider);
    return RefreshIndicator(
      onRefresh: () => ref.refresh(matchesProvider.future),
      child: AsyncView<List<MatchItem>>(
        value: m,
        onRetry: () => ref.invalidate(matchesProvider),
        data: (all) {
          final q = _q.toLowerCase();
          final list = all
              .where(
                (x) =>
                    q.isEmpty ||
                    x.user.fullName.toLowerCase().contains(q) ||
                    x.user.subtitle.toLowerCase().contains(q),
              )
              .toList();
          return ListView(
            padding: EdgeInsets.fromLTRB(context.hPad, 16, context.hPad, 120),
            children: [
              AppSearchBar(
                hint: 'Search matches',
                onChanged: (v) => setState(() => _q = v),
              ),
              const SizedBox(height: 16),
              if (all.isEmpty)
                SizedBox(
                  height: 420,
                  child: AppEmptyState(
                    icon: Icons.favorite_border_rounded,
                    title: 'Your next connection is waiting.',
                    message: 'Start discovering founders and investors.',
                    actionLabel: 'Start Discovering',
                    onAction: () => context.go('/discover'),
                  ),
                )
              else ...[
                Text('New matches', style: AppTypography.cardTitle),
                const SizedBox(height: 12),
                SizedBox(
                  height: 104,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: all.length.clamp(0, 12),
                    separatorBuilder: (_, _) => const SizedBox(width: 14),
                    itemBuilder: (_, i) => GestureDetector(
                      onTap: () => context.push('/profile/${all[i].user.id}'),
                      child: SizedBox(
                        width: 72,
                        child: Column(
                          children: [
                            AppAvatar(
                              name: all[i].user.fullName,
                              url: all[i].user.avatarUrl,
                              size: 68,
                              ring: true,
                              online: all[i].user.online,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              all[i].user.fullName.split(' ').first,
                              style: AppTypography.caption.copyWith(
                                color: AppColors.textPrimary,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                for (final x in list) ...[
                  _MatchTile(match: x),
                  const SizedBox(height: 10),
                ],
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _requestsTab() {
    final r = ref.watch(connectionRequestsProvider);
    return AsyncView<List<Json>>(
      value: r,
      onRetry: () => ref.invalidate(connectionRequestsProvider),
      data: (list) => list.isEmpty
          ? const AppEmptyState(
              icon: Icons.person_add_alt_outlined,
              title: 'No pending requests',
              message: 'Connection requests you receive will appear here.',
            )
          : ListView.separated(
              padding: EdgeInsets.fromLTRB(context.hPad, 16, context.hPad, 120),
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final req = list[i];
                final u = MatchUser(req['user'] as Json);
                Future<void> respond(String action) async {
                  try {
                    final res = await ref
                        .read(apiClientProvider)
                        .post<Json?>('/connections/${req['id']}/$action');
                    ref.invalidate(connectionRequestsProvider);
                    ref.invalidate(matchesProvider);
                    if (!mounted) return;
                    if (action == 'accept' && res?['conversationId'] != null) {
                      context.push('/messages/${res!['conversationId']}');
                    }
                  } catch (e) {
                    if (mounted) AppSnackbar.error(context, e);
                  }
                }

                return AppCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          AppAvatar(name: u.fullName, url: u.avatarUrl),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  u.fullName,
                                  style: AppTypography.bodyStrong,
                                ),
                                Text(u.subtitle, style: AppTypography.caption),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () => context.push('/profile/${u.id}'),
                            child: const Text('View'),
                          ),
                        ],
                      ),
                      if (req['message'] != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(
                            'â€œ${req['message']}â€',
                            style: AppTypography.secondary,
                          ),
                        ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: AppSecondaryButton(
                              label: 'Decline',
                              onPressed: () => respond('decline'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: AppPrimaryButton(
                              label: 'Accept',
                              onPressed: () => respond('accept'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  Widget _shortlistTab() {
    final s = ref.watch(shortlistProvider);
    return AsyncView<List<Json>>(
      value: s,
      onRetry: () => ref.invalidate(shortlistProvider),
      data: (list) => list.isEmpty
          ? const AppEmptyState(
              icon: Icons.bookmark_border_rounded,
              title: 'Your shortlist is empty',
              message:
                  'Tap the bookmark while discovering to save profiles for later.',
            )
          : ListView.separated(
              padding: EdgeInsets.fromLTRB(context.hPad, 16, context.hPad, 120),
              itemCount: list.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final u = MatchUser(list[i]['user'] as Json);
                return AppCard(
                  padding: const EdgeInsets.all(14),
                  onTap: () => context.push('/profile/${u.id}'),
                  child: Row(
                    children: [
                      AppAvatar(name: u.fullName, url: u.avatarUrl),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(u.fullName, style: AppTypography.bodyStrong),
                            Text(u.subtitle, style: AppTypography.caption),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove from shortlist',
                        icon: const Icon(Icons.bookmark_remove_outlined),
                        onPressed: () async {
                          await ref
                              .read(apiClientProvider)
                              .delete<dynamic>('/shortlists/${u.id}');
                          ref.invalidate(shortlistProvider);
                        },
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }
}

class _MatchTile extends ConsumerWidget {
  const _MatchTile({required this.match});
  final MatchItem match;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final u = match.user;
    return AppCard(
      padding: const EdgeInsets.all(14),
      onTap: match.conversationId == null
          ? null
          : () => context.push('/messages/${match.conversationId}'),
      child: Row(
        children: [
          AppAvatar(
            name: u.fullName,
            url: u.avatarUrl,
            size: 52,
            online: u.online,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        u.fullName,
                        style: AppTypography.bodyStrong,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (u.isDemo)
                      const Padding(
                        padding: EdgeInsets.only(left: 6),
                        child: DemoBadge(),
                      ),
                  ],
                ),
                Text(
                  u.subtitle,
                  style: AppTypography.caption,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  'Matched ${Fmt.relative(match.createdAt)} ago${match.compatibility != null ? ' Â· ${match.compatibility}% compatible' : ''}',
                  style: AppTypography.caption.copyWith(
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Match options',
            onSelected: (v) async {
              switch (v) {
                case 'profile':
                  context.push('/profile/${u.id}');
                case 'unmatch':
                  if (await AppDialog.confirm(
                    context,
                    title: 'Unmatch ${u.fullName}?',
                    message:
                        'You will no longer be able to message each other.',
                    confirmLabel: 'Unmatch',
                    destructive: true,
                  )) {
                    try {
                      await ref
                          .read(apiClientProvider)
                          .delete<dynamic>('/matches/${match.id}');
                      ref.invalidate(matchesProvider);
                    } catch (e) {
                      if (context.mounted) AppSnackbar.error(context, e);
                    }
                  }
                case 'report':
                  await SafetyActions.report(
                    context,
                    ref,
                    targetType: 'USER',
                    targetId: u.id,
                  );
                case 'block':
                  if (await SafetyActions.block(
                    context,
                    ref,
                    userId: u.id,
                    name: u.fullName,
                  )) {
                    ref.invalidate(matchesProvider);
                  }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'profile', child: Text('View profile')),
              PopupMenuItem(value: 'unmatch', child: Text('Unmatch')),
              PopupMenuItem(value: 'report', child: Text('Report')),
              PopupMenuItem(value: 'block', child: Text('Block')),
            ],
          ),
        ],
      ),
    );
  }
}
