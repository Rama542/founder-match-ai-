import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/authentication/session_controller.dart';
import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/responsive/responsive.dart';
import '../../../core/utilities/format.dart';
import '../../../core/widgets/buttons.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../shared/models/models.dart';
import '../../matchmaking/presentation/match_celebration.dart';
import '../../notifications/data/notifications_providers.dart';
import 'discovery_controller.dart';
import 'widgets/discovery_card_view.dart';
import 'widgets/filter_sheet.dart';
import 'widgets/swipe_deck.dart';

class DiscoverScreen extends ConsumerStatefulWidget {
  const DiscoverScreen({super.key});
  @override
  ConsumerState<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends ConsumerState<DiscoverScreen> {
  final _deck = SwipeDeckController();

  @override
  void dispose() {
    _deck.dispose();
    super.dispose();
  }

  Future<void> _handleSwipe(DiscoveryCard card, SwipeAction action) async {
    if (action == SwipeAction.details) {
      context.push('/profile/${card.userId}');
      return;
    }
    try {
      final r = await ref
          .read(discoveryControllerProvider.notifier)
          .swipe(card, interested: action == SwipeAction.interested);
      if (r.matched && r.match != null && mounted) {
        final me = ref.read(accountProvider)!;
        final convId = r.match!['conversationId'] as String?;
        await MatchCelebrationOverlay.show(
          context,
          me: me,
          match: r.match!,
          onMessage: () {
            if (convId != null) context.push('/messages/$convId');
          },
        );
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, e);
    }
  }

  Future<void> _undo() async {
    try {
      await ref.read(discoveryControllerProvider.notifier).undo();
    } catch (e) {
      if (mounted) AppSnackbar.error(context, e);
    }
  }

  Future<void> _bookmark(DiscoveryCard? card) async {
    if (card == null) return;
    try {
      await ref.read(discoveryControllerProvider.notifier).shortlist(card);
      if (mounted) {
        AppSnackbar.show(
          context,
          '${card.title} added to your shortlist',
          success: true,
        );
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, e);
    }
  }

  Future<void> _filters() async {
    final st = ref.read(discoveryControllerProvider);
    final f = await FilterSheet.show(context, st.filters);
    if (f != null) {
      await ref.read(discoveryControllerProvider.notifier).applyFilters(f);
    }
  }

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(accountProvider);
    final st = ref.watch(discoveryControllerProvider);
    final top = st.cards.firstOrNull;
    final wide = context.isExpanded;
    final content = Column(
      children: [
        _Header(
          account: account,
          filterCount: st.activeFilterCount,
          onFilters: _filters,
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: context.hPad),
          child: Column(
            children: [
              if (!wide) ...[
                _AIBanner(isFounder: account?.role == UserRole.founder),
                const SizedBox(height: 14),
              ],
              _ModeSelector(
                mode: st.mode,
                onChanged: (m) =>
                    ref.read(discoveryControllerProvider.notifier).setMode(m),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Expanded(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: context.hPad),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: _deckBody(st, account),
              ),
            ),
          ),
        ),
        _ActionBar(
          enabled: top != null,
          canUndo: st.history.isNotEmpty,
          onUndo: _undo,
          onPass: () => _deck.swipe(SwipeAction.pass),
          onDetails: () => _deck.swipe(SwipeAction.details),
          onInterested: () => _deck.swipe(SwipeAction.interested),
          onBookmark: () => _bookmark(top),
        ),
        SizedBox(height: context.isCompact ? 96 : 16),
      ],
    );

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: wide
            ? Row(
                children: [
                  Expanded(child: content),
                  SizedBox(
                    width: 340,
                    child: _RecommendationPanel(
                      card: top,
                      scoringAvailable: st.scoringAvailable,
                      isFounder: account?.role == UserRole.founder,
                    ),
                  ),
                ],
              )
            : content,
      ),
    );
  }

  Widget _deckBody(DiscoveryState st, Account? account) {
    if (st.loading && st.cards.isEmpty) {
      return const AppLoadingSkeleton(
        height: double.infinity,
        radius: AppRadius.profileCard,
      );
    }
    if (st.error != null && st.cards.isEmpty) {
      return AppErrorState(
        error: st.error!,
        onRetry: () => ref.read(discoveryControllerProvider.notifier).reload(),
      );
    }
    if (st.cards.isEmpty) {
      return AppEmptyState(
        icon: Icons.celebration_outlined,
        title: "You're all caught up!",
        message: st.mode == 'shortlisted'
            ? 'Bookmark profiles while discovering to review them here.'
            : 'Update your preferences to discover more ${account?.role == UserRole.founder ? 'investors' : 'investment opportunities'}.',
        actionLabel: st.activeFilterCount > 0 ? 'Adjust Filters' : 'Refresh',
        onAction: st.activeFilterCount > 0
            ? _filters
            : () => ref.read(discoveryControllerProvider.notifier).reload(),
      );
    }
    return Column(
      children: [
        if (!st.scoringAvailable)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'AI compatibility is temporarily unavailable — showing unranked profiles.',
              style: AppTypography.caption.copyWith(color: AppColors.warning),
              textAlign: TextAlign.center,
            ),
          ),
        Expanded(
          child: SwipeDeck<DiscoveryCard>(
            controller: _deck,
            items: st.cards,
            keyOf: (c) => c.userId,
            onSwipe: _handleSwipe,
            itemBuilder: (_, card, isTop) => DiscoveryCardView(card: card),
          ),
        ),
      ],
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header({
    required this.account,
    required this.filterCount,
    required this.onFilters,
  });
  final Account? account;
  final int filterCount;
  final VoidCallback onFilters;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadNotificationsProvider);
    final isFounder = account?.role == UserRole.founder;
    return Padding(
      padding: EdgeInsets.fromLTRB(context.hPad, 12, context.hPad, 14),
      child: Row(
        children: [
          GestureDetector(
            onTap: () => context.go('/me'),
            child: AppAvatar(
              name: account?.fullName ?? '',
              url: account?.avatarUrl,
              size: 48,
              ring: true,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(Fmt.greeting(), style: AppTypography.caption),
                    const SizedBox(width: 8),
                    if (account?.role != null)
                      AppBadge(label: account!.role!.label, dense: true),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  isFounder
                      ? 'Find your next big opportunity.'
                      : 'Discover promising startups.',
                  style: AppTypography.cardTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          AppIconButton(
            icon: Icons.notifications_none_rounded,
            tooltip: 'Notifications',
            badge: unread,
            onPressed: () => context.push('/notifications'),
          ),
          const SizedBox(width: 8),
          AppIconButton(
            icon: Icons.tune_rounded,
            tooltip: 'Filters',
            badge: filterCount,
            onPressed: onFilters,
            background: AppColors.lavender,
            foreground: AppColors.primary,
            bordered: false,
          ),
        ],
      ),
    );
  }
}

class _AIBanner extends StatelessWidget {
  const _AIBanner({required this.isFounder});
  final bool isFounder;
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 12, 14),
      decoration: BoxDecoration(
        gradient: primaryGradient,
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: AppShadows.glow,
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.auto_awesome_rounded, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isFounder
                      ? 'Investors picked for you'
                      : 'Startups picked for you',
                  style: AppTypography.bodyStrong.copyWith(color: Colors.white),
                ),
                Text(
                  'Ranked by compatibility with your preferences.',
                  style: AppTypography.caption.copyWith(color: Colors.white70),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () =>
                context.push(isFounder ? '/ai/dashboard' : '/pipeline'),
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            child: Text(isFounder ? 'View' : 'Pipeline'),
          ),
        ],
      ),
    ).animate().fadeIn(duration: 400.ms).moveY(begin: 8);
  }
}

class _ModeSelector extends StatelessWidget {
  const _ModeSelector({required this.mode, required this.onChanged});
  final String mode;
  final ValueChanged<String> onChanged;
  static const _modes = {
    'recommended': 'Recommended',
    'recent': 'Recently Active',
    'shortlisted': 'Shortlisted',
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          for (final e in _modes.entries)
            Expanded(
              child: Semantics(
                selected: mode == e.key,
                button: true,
                child: GestureDetector(
                  onTap: () => onChanged(e.key),
                  child: AnimatedContainer(
                    duration: AppDurations.medium,
                    curve: Curves.easeOutCubic,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: mode == e.key
                          ? AppColors.lavender
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      e.value,
                      style: AppTypography.caption.copyWith(
                        color: mode == e.key
                            ? AppColors.primary
                            : AppColors.textSecondary,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ActionBar extends StatelessWidget {
  const _ActionBar({
    required this.enabled,
    required this.canUndo,
    required this.onUndo,
    required this.onPass,
    required this.onDetails,
    required this.onInterested,
    required this.onBookmark,
  });
  final bool enabled, canUndo;
  final VoidCallback onUndo, onPass, onDetails, onInterested, onBookmark;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AppIconButton(
            icon: Icons.undo_rounded,
            tooltip: 'Undo last swipe',
            onPressed: canUndo ? onUndo : null,
            size: 48,
            foreground: canUndo ? AppColors.warning : AppColors.border,
          ),
          const SizedBox(width: 14),
          AppIconButton(
            icon: Icons.close_rounded,
            tooltip: 'Pass',
            onPressed: enabled ? onPass : null,
            size: 58,
            foreground: AppColors.error,
          ),
          const SizedBox(width: 14),
          Tooltip(
            message: 'Interested',
            child: Semantics(
              button: true,
              label: 'Interested',
              child: GestureDetector(
                onTap: enabled ? onInterested : null,
                child: AnimatedOpacity(
                  opacity: enabled ? 1 : 0.5,
                  duration: AppDurations.fast,
                  child: Container(
                    width: 76,
                    height: 76,
                    decoration: BoxDecoration(
                      gradient: primaryGradient,
                      shape: BoxShape.circle,
                      boxShadow: AppShadows.glow,
                    ),
                    child: const Icon(
                      Icons.favorite_rounded,
                      color: Colors.white,
                      size: 36,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          AppIconButton(
            icon: Icons.info_outline_rounded,
            tooltip: 'View details',
            onPressed: enabled ? onDetails : null,
            size: 58,
            foreground: AppColors.primary,
          ),
          const SizedBox(width: 14),
          AppIconButton(
            icon: Icons.bookmark_border_rounded,
            tooltip: 'Shortlist',
            onPressed: enabled ? onBookmark : null,
            size: 48,
            foreground: AppColors.primary,
          ),
        ],
      ),
    );
  }
}

/// Desktop right-hand panel: explains the current recommendation.
class _RecommendationPanel extends StatelessWidget {
  const _RecommendationPanel({
    required this.card,
    required this.scoringAvailable,
    required this.isFounder,
  });
  final DiscoveryCard? card;
  final bool scoringAvailable;
  final bool isFounder;

  @override
  Widget build(BuildContext context) {
    final c = card?.compatibility;
    const names = {
      'industry': 'Industry alignment',
      'stage': 'Funding stage',
      'amount': 'Investment amount',
      'thesis': 'Thesis alignment',
      'geography': 'Geography',
    };
    return Container(
      margin: const EdgeInsets.fromLTRB(0, 16, 20, 16),
      child: ListView(
        children: [
          _AIBanner(isFounder: isFounder),
          const SizedBox(height: 16),
          AppCard(
            child: card == null
                ? Text('No profile selected', style: AppTypography.secondary)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Why ${card!.title}?',
                        style: AppTypography.cardTitle,
                      ),
                      const SizedBox(height: 12),
                      if (c?.score == null)
                        Text(
                          scoringAvailable
                              ? 'Compatibility could not be computed for this profile.'
                              : 'Compatibility scoring is temporarily unavailable.',
                          style: AppTypography.secondary,
                        )
                      else ...[
                        for (final r in c!.reasons)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.check_circle_rounded,
                                  size: 16,
                                  color: AppColors.success,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    r,
                                    style: AppTypography.secondary.copyWith(
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const Divider(height: 24),
                        for (final e
                            in (c.breakdown ?? const <String, double>{})
                                .entries) ...[
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  names[e.key] ?? e.key,
                                  style: AppTypography.caption,
                                ),
                              ),
                              Text(
                                '${(e.value * 100).round()}%',
                                style: AppTypography.caption.copyWith(
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: e.value,
                              minHeight: 6,
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                      ],
                      const SizedBox(height: 8),
                      Text(
                        'Compatibility reflects stated preferences only and does not guarantee interest.',
                        style: AppTypography.caption,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Keyboard: ← pass · → interested · ↑ details',
                        style: AppTypography.caption.copyWith(
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}
