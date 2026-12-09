import 'package:flutter/material.dart';

import '../../../../core/design_system/tokens.dart';
import '../../../../core/design_system/typography.dart';
import '../../../../core/utilities/format.dart';
import '../../../../core/widgets/ai_widgets.dart';
import '../../../../core/widgets/surfaces.dart';
import '../../../../shared/models/models.dart';

/// Large premium profile card used in the swipe deck. Shows an investor (to founders)
/// or a startup (to investors). Details beyond the essentials live on the full profile.
class DiscoveryCardView extends StatelessWidget {
  const DiscoveryCardView({super.key, required this.card, this.onDetails});
  final DiscoveryCard card;
  final VoidCallback? onDetails;

  @override
  Widget build(BuildContext context) {
    final c = card;
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.profileCard),
        boxShadow: AppShadows.card,
        border: Border.all(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, box) {
          final photoH = box.maxHeight * (c.isInvestor ? 0.56 : 0.5);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: photoH,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Hero(
                      tag: 'profile-image-${c.userId}',
                      child: AppNetworkImage(
                        url: c.imageUrl,
                        semanticLabel: c.title,
                        fallback: Container(
                          decoration: const BoxDecoration(
                            gradient: primaryGradient,
                          ),
                          child: Center(
                            child: Icon(
                              c.isInvestor
                                  ? Icons.account_balance_rounded
                                  : Icons.rocket_launch_rounded,
                              color: Colors.white54,
                              size: 72,
                            ),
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
                            Colors.transparent,
                            Colors.transparent,
                            Color(0xCC172033),
                          ],
                          stops: [0, 0.45, 1],
                        ),
                      ),
                    ),
                    Positioned(
                      top: 16,
                      left: 16,
                      right: 16,
                      child: Row(
                        children: [
                          if (c.isDemo) const DemoBadge(onDark: true),
                          const Spacer(),
                          CompatibilityBadge(
                            score: c.compatibility.score,
                            onDark: true,
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 20,
                      right: 20,
                      bottom: 18,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (!c.isInvestor) ...[
                            Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2,
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: AppNetworkImage(
                                url: c.startup['logoUrl'] as String?,
                                fallback: const Icon(
                                  Icons.business_rounded,
                                  color: AppColors.primary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                          ],
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        c.title,
                                        style: AppTypography.pageTitle.copyWith(
                                          color: Colors.white,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    if (c.verified) ...[
                                      const SizedBox(width: 6),
                                      const Icon(
                                        Icons.verified_rounded,
                                        color: Colors.white,
                                        size: 20,
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  c.isInvestor
                                      ? [
                                          c.headline,
                                          c.investor['firmName'],
                                        ].whereType<String>().join(' · ')
                                      : (c.startup['tagline'] as String? ?? ''),
                                  style: AppTypography.secondary.copyWith(
                                    color: Colors.white.withValues(alpha: 0.9),
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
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
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                  child: c.isInvestor
                      ? _InvestorDetails(card: c)
                      : _StartupDetails(card: c),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _InvestorDetails extends StatelessWidget {
  const _InvestorDetails({required this.card});
  final DiscoveryCard card;
  @override
  Widget build(BuildContext context) {
    final i = card.investor;
    final stages = ((i['preferredStages'] as List?) ?? const [])
        .map((s) => fundingStages[s] ?? s)
        .join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            if (i['investorType'] != null)
              AppBadge(
                label: investorTypes[i['investorType']] ?? '',
                icon: Icons.badge_outlined,
              ),
            if (card.location != null)
              AppBadge(
                label: card.location!,
                icon: Icons.place_outlined,
                color: AppColors.textSecondary,
                background: AppColors.incoming,
              ),
            if (i['yearsExperience'] != null)
              AppBadge(
                label: '${i['yearsExperience']} yrs',
                icon: Icons.workspace_premium_outlined,
                color: AppColors.textSecondary,
                background: AppColors.incoming,
              ),
          ],
        ),
        const SizedBox(height: 12),
        _kv(
          Icons.payments_outlined,
          'Investment range',
          Fmt.range(
            i['minInvestment'] as num?,
            i['maxInvestment'] as num?,
            i['currency'] as String? ?? 'INR',
          ),
        ),
        if (stages.isNotEmpty) _kv(Icons.trending_up_rounded, 'Stages', stages),
        const SizedBox(height: 6),
        Expanded(
          // Show only whole rows of chips: clip exactly at a row boundary so a chip that does not
          // fit on small phones is hidden instead of being cut in half.
          child: LayoutBuilder(
            builder: (context, box) {
              const chipH = 32.0, gap = 6.0;
              final rows = ((box.maxHeight + gap) / (chipH + gap)).floor();
              if (rows <= 0) return const SizedBox.shrink();
              return Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  height: rows * chipH + (rows - 1) * gap,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: gap,
                    clipBehavior: Clip.hardEdge,
                    children: [
                      for (final n in card.industryNames.take(5))
                        SizedBox(
                          height: chipH,
                          child: Chip(
                            label: Text(n),
                            visualDensity: VisualDensity.compact,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        if (card.compatibility.reasons.isNotEmpty)
          Row(
            children: [
              const Icon(
                Icons.auto_awesome_rounded,
                size: 14,
                color: AppColors.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  card.compatibility.reasons.first,
                  style: AppTypography.caption.copyWith(
                    color: AppColors.primary,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _StartupDetails extends StatelessWidget {
  const _StartupDetails({required this.card});
  final DiscoveryCard card;
  @override
  Widget build(BuildContext context) {
    final s = card.startup;
    final traction = s['traction'] as Map<String, dynamic>?;
    final assessment = s['assessment'] as Map<String, dynamic>?;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            AppAvatar(name: card.fullName, url: card.avatarUrl, size: 28),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${card.fullName} · Founder',
                style: AppTypography.caption.copyWith(
                  color: AppColors.textPrimary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            FundingStageBadge(stage: s['stage'] as String?),
          ],
        ),
        const SizedBox(height: 10),
        _kv(
          Icons.savings_outlined,
          'Funding required',
          Fmt.money(
            s['fundingRequired'] as num?,
            s['currency'] as String? ?? 'INR',
          ),
        ),
        if (traction?['activeCustomers'] != null)
          _kv(
            Icons.groups_2_outlined,
            'Active customers',
            '${Fmt.number(traction!['activeCustomers'] as num)}${traction['verified'] == true ? ' · verified' : ' · self-reported'}',
          ),
        if (card.industryNames.isNotEmpty)
          _kv(
            Icons.category_outlined,
            'Industry',
            card.industryNames.take(3).join(', '),
          ),
        const Spacer(),
        // The two AI values are deliberately separated and labelled.
        Row(
          children: [
            Expanded(
              child: _MetricTile(
                label: 'AI Assessment',
                hint: 'Rubric score',
                value: assessment?['score'] == null
                    ? 'Not assessed'
                    : '${assessment!['score']}/100',
                trailing: assessment?['stars'] == null
                    ? null
                    : StarRating(stars: assessment!['stars'] as int, size: 12),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MetricTile(
                label: 'Compatibility',
                hint: 'With your preferences',
                value: card.compatibility.score == null
                    ? 'Unavailable'
                    : '${card.compatibility.score}%',
              ),
            ),
          ],
        ),
      ],
    );
  }
}

Widget _kv(IconData icon, String k, String v) => Padding(
  padding: const EdgeInsets.only(bottom: 6),
  child: Row(
    children: [
      Icon(icon, size: 16, color: AppColors.primary),
      const SizedBox(width: 8),
      Text('$k: ', style: AppTypography.caption),
      Expanded(
        child: Text(
          v,
          style: AppTypography.caption.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
          overflow: TextOverflow.ellipsis,
        ),
      ),
    ],
  ),
);

class _MetricTile extends StatelessWidget {
  const _MetricTile({
    required this.label,
    required this.hint,
    required this.value,
    this.trailing,
  });
  final String label, hint, value;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: AppColors.lavender,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTypography.caption.copyWith(
            color: AppColors.primary,
            fontWeight: FontWeight.w700,
            fontSize: 11,
          ),
        ),
        Text(value, style: AppTypography.bodyStrong.copyWith(fontSize: 15)),
        Row(
          children: [
            Flexible(
              child: Text(
                hint,
                style: AppTypography.caption.copyWith(fontSize: 10),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 4), trailing!],
          ],
        ),
      ],
    ),
  );
}
