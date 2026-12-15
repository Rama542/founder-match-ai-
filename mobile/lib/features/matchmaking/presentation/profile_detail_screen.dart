import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/app_config.dart';
import '../../../core/authentication/session_controller.dart';
import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/providers.dart';
import '../../../core/responsive/responsive.dart';
import '../../../core/utilities/format.dart';
import '../../../core/widgets/ai_widgets.dart';
import '../../../core/widgets/buttons.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../shared/models/models.dart';
import '../../discovery/presentation/discovery_controller.dart';
import '../../founder_profile/data/profile_repository.dart';
import '../../meetings/presentation/schedule_meeting_sheet.dart';
import 'match_celebration.dart';
import 'matches_providers.dart';
import 'safety_actions.dart';

class ProfileDetailScreen extends ConsumerWidget {
  const ProfileDetailScreen({super.key, required this.userId});
  final String userId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(userProfileProvider(userId));
    return Scaffold(
      body: AsyncView<Profile>(
        value: p,
        onRetry: () => ref.invalidate(userProfileProvider(userId)),
        loading: const SafeArea(
          child: Padding(
            padding: EdgeInsets.all(20),
            child: AppLoadingSkeleton(count: 4, height: 120),
          ),
        ),
        data: (profile) => _ProfileBody(profile: profile),
      ),
    );
  }
}

class _ProfileBody extends ConsumerWidget {
  const _ProfileBody({required this.profile});
  final Profile profile;

  Future<void> _open(BuildContext context, String url) async {
    if (!await launchUrl(
          Uri.parse(AppConfig.resolveUrl(url)),
          mode: LaunchMode.externalApplication,
        ) &&
        context.mounted) {
      AppSnackbar.show(context, 'Could not open link', error: true);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(accountProvider);
    final isMe = me?.id == profile.id;
    final s = profile.startup;
    final inv = profile.investor;
    final matched = profile.access == 'MATCHED';
    final match = ref
        .watch(matchesProvider)
        .value
        ?.where((m) => m.user.id == profile.id)
        .firstOrNull;
    final image = s?.coverUrl ?? profile.coverUrl ?? profile.avatarUrl;

    Future<void> act(Future<void> Function() f, [String? done]) async {
      try {
        await f();
        ref.invalidate(userProfileProvider(profile.id));
        if (done != null && context.mounted) {
          AppSnackbar.show(context, done, success: true);
        }
      } catch (e) {
        if (context.mounted) AppSnackbar.error(context, e);
      }
    }

    final api = ref.read(apiClientProvider);
    return CustomScrollView(
      slivers: [
        SliverAppBar(
          expandedHeight: context.isCompact ? 320 : 380,
          pinned: true,
          stretch: true,
          backgroundColor: AppColors.background,
          leading: Padding(
            padding: const EdgeInsets.all(6),
            child: AppIconButton(
              icon: Icons.arrow_back_rounded,
              tooltip: 'Back',
              onPressed: () =>
                  context.canPop() ? context.pop() : context.go('/discover'),
              size: 44,
            ),
          ),
          actions: [
            if (!isMe)
              PopupMenuButton<String>(
                tooltip: 'More actions',
                icon: const CircleAvatar(
                  backgroundColor: Colors.white,
                  child: Icon(
                    Icons.more_horiz_rounded,
                    color: AppColors.textPrimary,
                  ),
                ),
                onSelected: (v) async {
                  if (v == 'report') {
                    return SafetyActions.report(
                      context,
                      ref,
                      targetType: 'USER',
                      targetId: profile.id,
                    );
                  }
                  if (v == 'block' &&
                      await SafetyActions.block(
                        context,
                        ref,
                        userId: profile.id,
                        name: profile.fullName,
                      ) &&
                      context.mounted) {
                    ref.invalidate(matchesProvider);
                    ref.read(discoveryControllerProvider.notifier).reload();
                    context.go('/discover');
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'report', child: Text('Report')),
                  PopupMenuItem(value: 'block', child: Text('Block')),
                ],
              ),
            const SizedBox(width: 8),
          ],
          flexibleSpace: FlexibleSpaceBar(
            background: Stack(
              fit: StackFit.expand,
              children: [
                Hero(
                  tag: 'profile-image-${profile.id}',
                  child: AppNetworkImage(
                    url: image,
                    fallback: Container(
                      decoration: const BoxDecoration(
                        gradient: primaryGradient,
                      ),
                    ),
                  ),
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.black26,
                        Colors.transparent,
                        Color(0xDD172033),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: 24,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      AppAvatar(
                        name: profile.fullName,
                        url: profile.avatarUrl,
                        size: 72,
                        ring: true,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    profile.fullName,
                                    style: AppTypography.pageTitle.copyWith(
                                      color: Colors.white,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (profile.verified)
                                  const Padding(
                                    padding: EdgeInsets.only(left: 6),
                                    child: Icon(
                                      Icons.verified_rounded,
                                      color: Colors.white,
                                    ),
                                  ),
                              ],
                            ),
                            if (profile.headline != null)
                              Text(
                                profile.headline!,
                                style: AppTypography.secondary.copyWith(
                                  color: Colors.white70,
                                ),
                                maxLines: 2,
                              ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              children: [
                                if (profile.role != null)
                                  AppBadge(
                                    label: profile.role!.label,
                                    color: Colors.white,
                                    background: Colors.white24,
                                    dense: true,
                                  ),
                                if (profile.isDemo)
                                  const DemoBadge(onDark: true),
                                if (matched)
                                  const AppBadge(
                                    label: 'Matched',
                                    color: Colors.white,
                                    background: Colors.white24,
                                    dense: true,
                                    icon: Icons.handshake_rounded,
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: MaxWidth(
            child: Padding(
              padding: EdgeInsets.fromLTRB(context.hPad, 20, context.hPad, 120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (!isMe) _actions(context, ref, api, matched, match, act),
                  const SizedBox(height: 16),
                  if (profile.bio != null) ...[
                    _section(
                      'About',
                      Text(profile.bio!, style: AppTypography.body),
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (inv != null) ...[
                    _investorSection(inv),
                    const SizedBox(height: 14),
                  ],
                  if (s != null)
                    ..._startupSections(context, s, ref, matched, isMe),
                  if (profile.skills.isNotEmpty || profile.experience != null)
                    _section(
                      'Experience',
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (profile.experience != null)
                            Text(
                              profile.experience!,
                              style: AppTypography.body,
                            ),
                          if (profile.education != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                profile.education!,
                                style: AppTypography.secondary,
                              ),
                            ),
                          if (profile.skills.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 12),
                              child: Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: [
                                  for (final k in profile.skills)
                                    Chip(label: Text(k)),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 14),
                  _section(
                    'Details',
                    Column(
                      children: [
                        if (profile.location != null)
                          InfoRow(
                            icon: Icons.place_outlined,
                            label: 'Location',
                            value: profile.location!,
                          ),
                        InfoRow(
                          icon: Icons.people_outline_rounded,
                          label: 'Followers',
                          value: '${profile.followerCount}',
                        ),
                        if (profile.linkedinUrl != null)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(
                              Icons.link_rounded,
                              color: AppColors.primary,
                            ),
                            title: const Text('LinkedIn'),
                            onTap: () => _open(context, profile.linkedinUrl!),
                          ),
                        if (profile.website != null)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(
                              Icons.language_rounded,
                              color: AppColors.primary,
                            ),
                            title: Text(profile.website!),
                            onTap: () => _open(context, profile.website!),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _actions(
    BuildContext context,
    WidgetRef ref,
    dynamic api,
    bool matched,
    MatchItem? match,
    Future<void> Function(Future<void> Function(), [String?]) act,
  ) {
    final me = ref.read(accountProvider);
    final complementary =
        (me?.role == UserRole.founder && profile.role == UserRole.investor) ||
        (me?.role == UserRole.investor && profile.role == UserRole.founder) ||
        me?.role == UserRole.mentor;
    final widgets = <Widget>[];
    if (matched) {
      widgets.add(
        AppPrimaryButton(
          label: 'Message',
          icon: Icons.chat_bubble_rounded,
          onPressed: match?.conversationId == null
              ? null
              : () => context.push('/messages/${match!.conversationId}'),
        ),
      );
      widgets.add(const SizedBox(height: 10));
      widgets.add(
        AppSecondaryButton(
          label: 'Schedule meeting',
          icon: Icons.event_available_rounded,
          onPressed: () => ScheduleMeetingSheet.show(
            context,
            inviteeId: profile.id,
            inviteeName: profile.fullName,
          ),
        ),
      );
    } else if (complementary) {
      widgets.add(
        Row(
          children: [
            Expanded(
              child: AppSecondaryButton(
                label: 'Pass',
                icon: Icons.close_rounded,
                onPressed: () => act(() async {
                  await api.post<dynamic>(
                    '/swipes',
                    data: {'targetUserId': profile.id, 'direction': 'PASS'},
                  );
                  if (context.mounted) context.pop();
                }),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: AppPrimaryButton(
                label: 'Interested',
                icon: Icons.favorite_rounded,
                onPressed: () => act(() async {
                  final r = await api.post<Map<String, dynamic>>(
                    '/swipes',
                    data: {
                      'targetUserId': profile.id,
                      'direction': 'INTERESTED',
                    },
                  );
                  ref.invalidate(matchesProvider);
                  if (r['matched'] == true && context.mounted) {
                    await MatchCelebrationOverlay.show(
                      context,
                      me: me!,
                      match: r['match'] as Json,
                      onMessage: () {
                        final cid = (r['match'] as Json)['conversationId'];
                        if (cid != null) context.push('/messages/$cid');
                      },
                    );
                  } else if (context.mounted) {
                    AppSnackbar.show(
                      context,
                      'Interest sent. You’ll be notified if it’s mutual.',
                      success: true,
                    );
                  }
                }),
              ),
            ),
          ],
        ),
      );
      widgets.add(const SizedBox(height: 10));
      widgets.add(
        AppSecondaryButton(
          label: 'Send connection request',
          icon: Icons.person_add_alt_1_rounded,
          onPressed: () => _connect(context, ref, act),
        ),
      );
    }
    widgets.add(const SizedBox(height: 10));
    widgets.add(
      Row(
        children: [
          Expanded(
            child: AppSecondaryButton(
              label: profile.shortlisted ? 'Shortlisted' : 'Shortlist',
              icon: profile.shortlisted
                  ? Icons.bookmark_rounded
                  : Icons.bookmark_border_rounded,
              onPressed: () => act(
                () => profile.shortlisted
                    ? api.delete<dynamic>('/shortlists/${profile.id}')
                    : api.post<dynamic>(
                        '/shortlists',
                        data: {'targetUserId': profile.id},
                      ),
                profile.shortlisted
                    ? 'Removed from shortlist'
                    : 'Added to shortlist',
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AppSecondaryButton(
              label: profile.following ? 'Following' : 'Follow',
              icon: profile.following ? Icons.check_rounded : Icons.add_rounded,
              onPressed: () => act(
                () => profile.following
                    ? api.delete<dynamic>('/users/${profile.id}/follow')
                    : api.post<dynamic>('/users/${profile.id}/follow'),
              ),
            ),
          ),
        ],
      ),
    );
    if (me?.role == UserRole.investor && profile.startup != null) {
      widgets.add(const SizedBox(height: 10));
      widgets.add(
        AppSecondaryButton(
          label: 'Add to pipeline',
          icon: Icons.view_kanban_outlined,
          onPressed: () => act(
            () => api.post<dynamic>(
              '/pipeline',
              data: {'startupId': profile.startup!.id, 'stage': 'SHORTLISTED'},
            ),
            'Added to your investment pipeline',
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: widgets,
    );
  }

  Future<void> _connect(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function(Future<void> Function(), [String?]) act,
  ) async {
    final c = TextEditingController();
    final send = await AppBottomSheet.show<bool>(
      context,
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          24,
          0,
          24,
          24 + MediaQuery.viewInsetsOf(ctx).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Connect with ${profile.fullName}',
              style: AppTypography.section,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: c,
              maxLines: 4,
              maxLength: 500,
              decoration: const InputDecoration(
                hintText: 'Add a short, personal note (optional)',
              ),
            ),
            const SizedBox(height: 12),
            AppPrimaryButton(
              label: 'Send request',
              onPressed: () => Navigator.pop(ctx, true),
            ),
          ],
        ),
      ),
    );
    if (send == true) {
      await act(
        () => ref
            .read(apiClientProvider)
            .post<dynamic>(
              '/connections',
              data: {
                'toUserId': profile.id,
                if (c.text.trim().isNotEmpty) 'message': c.text.trim(),
              },
            ),
        'Connection request sent',
      );
    }
  }

  Widget _section(String title, Widget child) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: AppTypography.cardTitle),
        const SizedBox(height: 12),
        child,
      ],
    ),
  );

  Widget _investorSection(InvestorDetails i) => _section(
    'Investment profile',
    Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InfoRow(
          icon: Icons.business_rounded,
          label: 'Firm',
          value: i.firmName ?? 'Independent',
        ),
        InfoRow(
          icon: Icons.badge_outlined,
          label: 'Investor type',
          value: investorTypes[i.investorType] ?? '—',
        ),
        InfoRow(
          icon: Icons.payments_outlined,
          label: 'Investment range',
          value: Fmt.range(i.minInvestment, i.maxInvestment, i.currency),
        ),
        InfoRow(
          icon: Icons.trending_up_rounded,
          label: 'Stages',
          value: i.preferredStages.map((s) => fundingStages[s]).join(', '),
        ),
        if (i.yearsExperience != null)
          InfoRow(
            icon: Icons.workspace_premium_outlined,
            label: 'Experience',
            value: '${i.yearsExperience} years',
          ),
        if (i.preferredGeographies.isNotEmpty)
          InfoRow(
            icon: Icons.public_rounded,
            label: 'Markets',
            value: i.preferredGeographies.join(', '),
          ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [for (final n in i.industries) Chip(label: Text(n.name))],
        ),
        if (i.thesis != null) ...[
          const SizedBox(height: 14),
          Text('Investment thesis', style: AppTypography.bodyStrong),
          const SizedBox(height: 4),
          Text(i.thesis!, style: AppTypography.body),
        ],
        if (i.portfolioCompanies.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text('Portfolio', style: AppTypography.bodyStrong),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final p in i.portfolioCompanies) AppBadge(label: p),
            ],
          ),
        ],
        if (i.mentorshipAvailable) ...[
          const SizedBox(height: 12),
          const AppBadge(
            label: 'Available for mentorship',
            icon: Icons.school_outlined,
            color: AppColors.success,
          ),
        ],
      ],
    ),
  );

  List<Widget> _startupSections(
    BuildContext context,
    Startup s,
    WidgetRef ref,
    bool matched,
    bool isMe,
  ) {
    final m = s.metrics;
    final deck = s.documents.where((d) => d.kind == 'PITCH_DECK').firstOrNull;
    final a = s.latestAssessment;
    return [
      _section(
        s.name,
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (s.tagline != null)
              Text(s.tagline!, style: AppTypography.bodyStrong),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                FundingStageBadge(stage: s.stage),
                for (final i in s.industries)
                  AppBadge(
                    label: i.name,
                    color: AppColors.textSecondary,
                    background: AppColors.incoming,
                  ),
                if (s.verificationStatus == 'VERIFIED')
                  const AppBadge(
                    label: 'Verified startup',
                    icon: Icons.verified_rounded,
                  ),
              ],
            ),
            if (s.description != null) ...[
              const SizedBox(height: 12),
              Text(s.description!, style: AppTypography.body),
            ],
            const SizedBox(height: 12),
            InfoRow(
              icon: Icons.savings_outlined,
              label: 'Funding required',
              value: Fmt.money(s.fundingRequired, s.currency),
            ),
            if (s.teamSize != null)
              InfoRow(
                icon: Icons.groups_outlined,
                label: 'Team size',
                value: '${s.teamSize}',
              ),
            if (s.headquarters != null)
              InfoRow(
                icon: Icons.location_city_outlined,
                label: 'Headquarters',
                value: s.headquarters!,
              ),
            if (s.productStatus != null)
              InfoRow(
                icon: Icons.build_circle_outlined,
                label: 'Product',
                value: productStatuses[s.productStatus] ?? '',
              ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      _section(
        'Business',
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final e in {
              'Problem': s.problem,
              'Solution': s.solution,
              'Target market': s.targetMarket,
              'Business model': s.businessModel,
              'Revenue model': s.revenueModel,
              'Competitive edge': s.usp,
              'Competitors': s.competitors,
            }.entries)
              if (e.value != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        e.key,
                        style: AppTypography.caption.copyWith(
                          color: AppColors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(e.value!, style: AppTypography.body),
                    ],
                  ),
                ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      _section(
        'Traction & financials',
        s.financialsHidden
            ? Row(
                children: [
                  const Icon(
                    Icons.lock_outline_rounded,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      s.financialsVisibility == 'PRIVATE'
                          ? 'The founder keeps financials private.'
                          : 'Financial details are shared with matches only.',
                      style: AppTypography.secondary,
                    ),
                  ),
                ],
              )
            : m == null
            ? Text('No metrics reported yet.', style: AppTypography.secondary)
            : Column(
                children: [
                  InfoRow(
                    icon: Icons.groups_2_outlined,
                    label: 'Active customers',
                    value: Fmt.number(m.activeCustomers),
                  ),
                  InfoRow(
                    icon: Icons.currency_rupee_rounded,
                    label: 'MRR',
                    value: Fmt.money(m.mrr, s.currency),
                  ),
                  InfoRow(
                    icon: Icons.show_chart_rounded,
                    label: 'Revenue growth',
                    value: m.revenueGrowthPct == null
                        ? '—'
                        : '${m.revenueGrowthPct}% MoM',
                  ),
                  InfoRow(
                    icon: Icons.hourglass_bottom_rounded,
                    label: 'Runway',
                    value: m.runwayMonths == null
                        ? '—'
                        : '${m.runwayMonths} months',
                  ),
                  InfoRow(
                    icon: Icons.account_balance_wallet_outlined,
                    label: 'Raised to date',
                    value: Fmt.money(s.fundingRaised, s.currency),
                  ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      m.verified
                          ? 'Metrics verified by FounderMatch'
                          : 'Founder-reported, not independently verified',
                      style: AppTypography.caption,
                    ),
                  ),
                ],
              ),
      ),
      const SizedBox(height: 14),
      _section(
        'AI assessment',
        a == null
            ? Text(
                'This startup has not been assessed yet.',
                style: AppTypography.secondary,
              )
            : Row(
                children: [
                  AIScoreRing(score: a.score, size: 84, stroke: 8),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (a.stars != null) StarRating(stars: a.stars!),
                        const SizedBox(height: 4),
                        Text(
                          a.status == 'COMPLETED'
                              ? 'Rubric-based assessment from ${Fmt.date(a.createdAt)}'
                              : 'More information needed for a score',
                          style: AppTypography.secondary,
                        ),
                        TextButton(
                          onPressed: () =>
                              context.push('/ai/assessments/${a.id}'),
                          child: const Text('View assessment'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
      const SizedBox(height: 14),
      _section(
        'Pitch & media',
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (deck != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.picture_as_pdf_rounded,
                  color: AppColors.error,
                ),
                title: Text(deck.title),
                subtitle: const Text('Secure link · expires shortly'),
                trailing: const Icon(Icons.open_in_new_rounded),
                onTap: () => _open(context, deck.url),
              )
            else if (s.pitchDeckHidden)
              Text(
                'The pitch deck is available after you match.',
                style: AppTypography.secondary,
              )
            else
              Text('No pitch deck uploaded.', style: AppTypography.secondary),
            if (s.demoVideoUrl != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.play_circle_outline_rounded,
                  color: AppColors.primary,
                ),
                title: const Text('Product demo'),
                onTap: () => _open(context, s.demoVideoUrl!),
              ),
            if (s.documents.any((d) => d.mimeType.startsWith('image/')))
              SizedBox(
                height: 120,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final d in s.documents.where(
                      (d) => d.mimeType.startsWith('image/'),
                    ))
                      Padding(
                        padding: const EdgeInsets.only(right: 10),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: SizedBox(
                            width: 170,
                            child: AppNetworkImage(url: d.url),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 14),
    ];
  }
}
