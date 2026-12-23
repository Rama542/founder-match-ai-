import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/authentication/session_controller.dart';
import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/responsive/responsive.dart';
import '../../../core/utilities/format.dart';
import '../../../core/widgets/ai_widgets.dart';
import '../../../core/widgets/buttons.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../shared/models/models.dart';
import '../../community/data/feed_controller.dart';
import '../../community/presentation/post_card.dart';
import '../../founder_profile/data/profile_repository.dart';

/// "Profile" tab: the signed-in user's own profile, completion and shortcuts.
class MyProfileScreen extends ConsumerWidget {
  const MyProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(myProfileProvider);
    final account = ref.watch(accountProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text('Profile', style: AppTypography.pageTitle),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push('/settings'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(myProfileProvider.future),
        child: AsyncView<Profile>(
          value: p,
          onRetry: () => ref.invalidate(myProfileProvider),
          data: (profile) {
            final isFounder = profile.role == UserRole.founder;
            final s = profile.startup;
            final feedKey = 'author:${profile.id}';
            final posts = ref.watch(feedControllerProvider(feedKey));
            return MaxWidth(
              child: ListView(
                padding: EdgeInsets.fromLTRB(
                  context.hPad,
                  8,
                  context.hPad,
                  120,
                ),
                children: [
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(
                        AppRadius.profileCard,
                      ),
                      boxShadow: AppShadows.card,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        SizedBox(
                          height: 150,
                          width: double.infinity,
                          child: AppNetworkImage(
                            url: s?.coverUrl ?? profile.coverUrl,
                            fallback: Container(
                              decoration: const BoxDecoration(
                                gradient: primaryGradient,
                              ),
                            ),
                          ),
                        ),
                        Transform.translate(
                          offset: const Offset(0, -44),
                          child: AppAvatar(
                            name: profile.fullName,
                            url: profile.avatarUrl,
                            size: 96,
                            ring: true,
                          ),
                        ),
                        Transform.translate(
                          offset: const Offset(0, -32),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: Column(
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        profile.fullName,
                                        style: AppTypography.pageTitle,
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                    if (profile.verified)
                                      const Padding(
                                        padding: EdgeInsets.only(left: 6),
                                        child: VerifiedProfileBadge(size: 22),
                                      ),
                                  ],
                                ),
                                if (profile.headline != null)
                                  Text(
                                    profile.headline!,
                                    style: AppTypography.secondary,
                                    textAlign: TextAlign.center,
                                  ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 6,
                                  alignment: WrapAlignment.center,
                                  children: [
                                    if (profile.role != null)
                                      AppBadge(label: profile.role!.label),
                                    if (profile.location != null)
                                      AppBadge(
                                        label: profile.location!,
                                        icon: Icons.place_outlined,
                                        color: AppColors.textSecondary,
                                        background: AppColors.incoming,
                                      ),
                                    if (account?.emailVerified == false)
                                      AppBadge(
                                        label: 'Email not verified',
                                        color: AppColors.warning,
                                        background: AppColors.warningSoft,
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 16),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        'Profile ${profile.completion}% complete',
                                        style: AppTypography.caption.copyWith(
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () => context.push(
                                        isFounder
                                            ? '/setup/founder?edit=1'
                                            : profile.role == UserRole.investor
                                            ? '/setup/investor?edit=1'
                                            : '/setup/mentor',
                                      ),
                                      child: const Text('Edit profile'),
                                    ),
                                  ],
                                ),
                                AnimatedProgressIndicator(
                                  value: profile.completion / 100,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (isFounder && s != null) ...[
                    AppCard(
                      onTap: () => context.push('/ai/dashboard'),
                      child: Row(
                        children: [
                          AIScoreRing(
                            score: s.latestAssessment?.score,
                            size: 72,
                            stroke: 7,
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(s.name, style: AppTypography.cardTitle),
                                Text(
                                  s.latestAssessment == null
                                      ? 'Run your first AI assessment'
                                      : 'Last assessed ${Fmt.date(s.latestAssessment!.createdAt)}',
                                  style: AppTypography.secondary,
                                ),
                                if (s.latestAssessment?.stars != null)
                                  StarRating(
                                    stars: s.latestAssessment!.stars!,
                                    size: 16,
                                  ),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right_rounded),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    AppCard(
                      child: Column(
                        children: [
                          InfoRow(
                            icon: Icons.trending_up_rounded,
                            label: 'Stage',
                            value: fundingStages[s.stage] ?? '—',
                          ),
                          InfoRow(
                            icon: Icons.savings_outlined,
                            label: 'Raising',
                            value: Fmt.money(s.fundingRequired, s.currency),
                          ),
                          InfoRow(
                            icon: Icons.picture_as_pdf_outlined,
                            label: 'Pitch deck',
                            value:
                                s.documents.any((d) => d.kind == 'PITCH_DECK')
                                ? 'Uploaded'
                                : 'Not uploaded',
                          ),
                          InfoRow(
                            icon: Icons.lock_outline_rounded,
                            label: 'Financials visible to',
                            value:
                                visibilityLabels[s.financialsVisibility] ?? '',
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (profile.investor != null)
                    AppCard(
                      child: Column(
                        children: [
                          InfoRow(
                            icon: Icons.business_rounded,
                            label: 'Firm',
                            value: profile.investor!.firmName ?? 'Independent',
                          ),
                          InfoRow(
                            icon: Icons.payments_outlined,
                            label: 'Range',
                            value: Fmt.range(
                              profile.investor!.minInvestment,
                              profile.investor!.maxInvestment,
                              profile.investor!.currency,
                            ),
                          ),
                          InfoRow(
                            icon: Icons.category_outlined,
                            label: 'Sectors',
                            value: profile.investor!.industries
                                .map((e) => e.name)
                                .join(', '),
                          ),
                          InfoRow(
                            icon: Icons.verified_outlined,
                            label: 'Verification',
                            value:
                                profile.investor!.verificationStatus[0] +
                                profile.investor!.verificationStatus
                                    .substring(1)
                                    .toLowerCase(),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 16),
                  _Shortcuts(
                    isFounder: isFounder,
                    isInvestor: profile.role == UserRole.investor,
                  ),
                  const SizedBox(height: 20),
                  Text('Your posts', style: AppTypography.section),
                  const SizedBox(height: 12),
                  if (posts.loading)
                    const AppLoadingSkeleton(height: 120)
                  else if (posts.posts.isEmpty)
                    Text(
                      'You haven’t posted yet.',
                      style: AppTypography.secondary,
                    )
                  else
                    for (final post in posts.posts.take(5))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: PostCard(
                          post: post,
                          feed: feedKey,
                          onOpen: () =>
                              context.push('/community/posts/${post.id}'),
                        ),
                      ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _Shortcuts extends StatelessWidget {
  const _Shortcuts({required this.isFounder, required this.isInvestor});
  final bool isFounder, isInvestor;
  @override
  Widget build(BuildContext context) {
    final items = [
      if (isFounder)
        (Icons.auto_awesome_rounded, 'AI Dashboard', '/ai/dashboard'),
      if (isFounder)
        (Icons.record_voice_over_outlined, 'AI Interview', '/ai/interview'),
      (Icons.forum_outlined, 'Pitch Assistant', '/ai/assistant'),
      if (isInvestor) (Icons.view_kanban_outlined, 'Pipeline', '/pipeline'),
      (Icons.event_note_rounded, 'Meetings', '/meetings'),
      (Icons.search_rounded, 'Search', '/search'),
      (Icons.settings_outlined, 'Settings', '/settings'),
    ];
    return GridView.count(
      crossAxisCount: context.isCompact ? 3 : 6,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.1,
      children: [
        for (final i in items)
          AppCard(
            padding: const EdgeInsets.all(8),
            onTap: () => context.push(i.$3),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(i.$1, color: AppColors.primary),
                const SizedBox(height: 6),
                Text(
                  i.$2,
                  style: AppTypography.caption.copyWith(
                    color: AppColors.textPrimary,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Shown at the bottom of settings.
class LogoutButton extends ConsumerWidget {
  const LogoutButton({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => AppSecondaryButton(
    label: 'Log out',
    icon: Icons.logout_rounded,
    destructive: true,
    onPressed: () => ref.read(sessionProvider.notifier).logout(),
  );
}
