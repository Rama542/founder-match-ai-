import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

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
import '../../founder_profile/data/profile_repository.dart';

final myStartupProvider = FutureProvider.autoDispose<Startup?>(
  (ref) => ref.watch(profileRepositoryProvider).myStartup(),
);

final assessmentHistoryProvider = FutureProvider.autoDispose
    .family<List<Assessment>, String>((ref, startupId) async {
      final list = await ref
          .watch(apiClientProvider)
          .get<List<dynamic>>('/ai/startups/$startupId/history');
      return list.map((e) => Assessment(e as Json)).toList();
    });

final investorRecsProvider = FutureProvider.autoDispose
    .family<List<Json>, String>((ref, startupId) async {
      final r = await ref
          .watch(apiClientProvider)
          .get<Json>('/ai/startups/$startupId/investor-recommendations');
      return (r['items'] as List).cast<Json>();
    });

final assessmentProvider = FutureProvider.autoDispose
    .family<Assessment, String>(
      (ref, id) async => Assessment(
        await ref.watch(apiClientProvider).get<Json>('/ai/assessments/$id'),
      ),
    );

Map<String, double> categoryScoreDeltas(
  Assessment current,
  List<Assessment> history,
) {
  if (!current.completed || current.rubricVersion.trim().isEmpty) {
    return const {};
  }

  Assessment? previous;
  for (final candidate in history) {
    if (candidate.completed &&
        candidate.rubricVersion == current.rubricVersion &&
        candidate.createdAt.isBefore(current.createdAt) &&
        (previous == null || candidate.createdAt.isAfter(previous.createdAt))) {
      previous = candidate;
    }
  }
  if (previous == null) return const {};

  final oldCategories = {for (final c in previous.categories) c.key: c};
  final deltas = <String, double>{};
  for (final category in current.categories) {
    final old = oldCategories[category.key];
    if (old != null && old.maxScore == category.maxScore) {
      deltas[category.key] = category.score - old.score;
    }
  }
  return deltas;
}

class AIDashboardScreen extends ConsumerStatefulWidget {
  const AIDashboardScreen({super.key});
  @override
  ConsumerState<AIDashboardScreen> createState() => _AIDashboardScreenState();
}

class _AIDashboardScreenState extends ConsumerState<AIDashboardScreen> {
  bool _running = false;
  String? _selectedId;

  Future<void> _run(Startup s) async {
    setState(() => _running = true);
    try {
      final r = await ref
          .read(apiClientProvider)
          .post<Json>('/ai/assessments', data: {'startupId': s.id});
      if (!mounted) return;
      ref.invalidate(assessmentHistoryProvider(s.id));
      ref.invalidate(investorRecsProvider(s.id));
      setState(() => _selectedId = r['id'] as String);
      AppSnackbar.show(context, 'Assessment complete', success: true);
    } catch (e) {
      if (mounted) AppSnackbar.error(context, e);
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final startup = ref.watch(myStartupProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Intelligence'),
        actions: [
          IconButton(
            tooltip: 'AI interview',
            icon: const Icon(Icons.record_voice_over_outlined),
            onPressed: () => context.push('/ai/interview'),
          ),
          IconButton(
            tooltip: 'Pitch assistant',
            icon: const Icon(Icons.forum_outlined),
            onPressed: () => context.push('/ai/assistant'),
          ),
          IconButton(
            tooltip: 'How assessments work',
            icon: const Icon(Icons.info_outline_rounded),
            onPressed: () => MethodologySheet.show(context),
          ),
        ],
      ),
      body: AsyncView<Startup?>(
        value: startup,
        onRetry: () => ref.invalidate(myStartupProvider),
        data: (s) {
          if (s == null) {
            return AppEmptyState(
              icon: Icons.rocket_launch_outlined,
              title: 'Create your startup first',
              message:
                  'Complete your startup profile to receive an AI assessment.',
              actionLabel: 'Edit Profile',
              onAction: () => context.push('/setup/founder?edit=1'),
            );
          }
          final history = ref.watch(assessmentHistoryProvider(s.id));
          return AsyncView<List<Assessment>>(
            value: history,
            onRetry: () => ref.invalidate(assessmentHistoryProvider(s.id)),
            data: (list) {
              final current =
                  list.where((a) => a.id == _selectedId).firstOrNull ??
                  list.firstOrNull;
              return ListView(
                padding: EdgeInsets.fromLTRB(context.hPad, 8, context.hPad, 48),
                children: [
                  // Phones stack the button under the title so the subtitle is not squeezed.
                  Builder(
                    builder: (context) {
                      final title = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(s.name, style: AppTypography.pageTitle),
                          Text(
                            current == null
                                ? 'AI Startup Assessment · not yet assessed'
                                : 'AI Startup Assessment · ${Fmt.date(current.createdAt)}',
                            style: AppTypography.secondary,
                          ),
                        ],
                      );
                      final button = AppPrimaryButton(
                        label: list.isEmpty
                            ? 'Run Assessment'
                            : 'Run New Assessment',
                        icon: Icons.auto_awesome_rounded,
                        expand: context.isCompact,
                        height: 48,
                        loading: _running,
                        onPressed: () => _run(s),
                      );
                      return context.isCompact
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                title,
                                const SizedBox(height: 12),
                                button,
                              ],
                            )
                          : Row(
                              children: [
                                Expanded(child: title),
                                button,
                              ],
                            );
                    },
                  ),
                  const SizedBox(height: 20),
                  if (current == null)
                    AppCard(
                      child: Column(
                        children: [
                          const Icon(
                            Icons.insights_rounded,
                            size: 48,
                            color: AppColors.primary,
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Get your first assessment',
                            style: AppTypography.section,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Our rubric engine evaluates your profile across 7 categories and explains every score.',
                            style: AppTypography.secondary,
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    )
                  else ...[
                    AssessmentBody(
                      assessment: current,
                      categoryDeltas: categoryScoreDeltas(current, list),
                    ),
                    const SizedBox(height: 20),
                    if (list.length > 1) ...[
                      SectionHeader(
                        'Assessment history',
                        subtitle:
                            'Tap a point to inspect a previous assessment',
                      ),
                      _HistoryChart(
                        history: list,
                        selectedId: current.id,
                        onSelect: (id) => setState(() => _selectedId = id),
                      ),
                      const SizedBox(height: 20),
                    ],
                    _InvestorRecommendations(startupId: s.id),
                  ],
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class AssessmentDetailScreen extends ConsumerWidget {
  const AssessmentDetailScreen({super.key, required this.id});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(assessmentProvider(id));
    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Assessment'),
        actions: [
          IconButton(
            tooltip: 'How assessments work',
            icon: const Icon(Icons.info_outline_rounded),
            onPressed: () => MethodologySheet.show(context),
          ),
        ],
      ),
      body: AsyncView<Assessment>(
        value: a,
        onRetry: () => ref.invalidate(assessmentProvider(id)),
        data: (x) => ListView(
          padding: EdgeInsets.all(context.hPad),
          children: [
            Text(x.startupName, style: AppTypography.pageTitle),
            Text(
              'Assessed ${Fmt.date(x.createdAt)}',
              style: AppTypography.secondary,
            ),
            const SizedBox(height: 16),
            AssessmentBody(assessment: x),
          ],
        ),
      ),
    );
  }
}

/// Score card + categories + insights. Shared by the founder dashboard and investor view.
class AssessmentBody extends StatelessWidget {
  const AssessmentBody({
    super.key,
    required this.assessment,
    this.categoryDeltas = const {},
  });
  final Assessment assessment;
  final Map<String, double> categoryDeltas;

  @override
  Widget build(BuildContext context) {
    final a = assessment;
    final scoreCard = Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: primaryGradient,
        borderRadius: BorderRadius.circular(AppRadius.profileCard),
        boxShadow: AppShadows.glow,
      ),
      child: Column(
        children: [
          AIScoreRing(
            score: a.overallScore,
            size: 170,
            onDark: true,
            caption: a.completed ? null : 'Insufficient data',
          ),
          const SizedBox(height: 14),
          Text(
            a.completed ? '${a.label} Assessment' : 'More information needed',
            style: AppTypography.section.copyWith(color: Colors.white),
          ),
          if (a.stars != null) ...[
            const SizedBox(height: 6),
            StarRating(stars: a.stars!, size: 24, onDark: true),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _whiteStat(
                  'Evidence completeness',
                  '${a.evidenceCompleteness}%',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _whiteStat(
                  'Confidence',
                  a.confidence[0] + a.confidence.substring(1).toLowerCase(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Rubric ${a.rubricVersion} · not a prediction of success',
            style: AppTypography.caption.copyWith(color: Colors.white70),
          ),
        ],
      ),
    );

    final categories = AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Category breakdown', style: AppTypography.cardTitle),
          if (categoryDeltas.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Compared with the nearest older completed assessment using this rubric.',
              style: AppTypography.caption,
            ),
          ],
          const SizedBox(height: 14),
          for (final c in a.categories)
            Semantics(
              label: '${c.label}: ${c.score} of ${c.maxScore}',
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: c.rationale == null
                    ? null
                    : () => _showCategory(context, c),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              c.label,
                              style: AppTypography.secondary.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            '${c.score % 1 == 0 ? c.score.toInt() : c.score.toStringAsFixed(1)}/${c.maxScore}',
                            style: AppTypography.bodyStrong.copyWith(
                              fontSize: 14,
                            ),
                          ),
                          if (categoryDeltas[c.key] case final delta?) ...[
                            const SizedBox(width: 8),
                            Text(
                              '${delta > 0
                                  ? '+'
                                  : delta < 0
                                  ? '-'
                                  : ''}${delta.abs() % 1 == 0 ? delta.abs().toInt() : delta.abs().toStringAsFixed(1)}',
                              semanticsLabel:
                                  '${delta > 0
                                      ? 'up'
                                      : delta < 0
                                      ? 'down'
                                      : 'no change'} ${delta.abs()} points since the previous assessment',
                              style: AppTypography.caption.copyWith(
                                color: delta > 0
                                    ? AppColors.success
                                    : delta < 0
                                    ? AppColors.error
                                    : AppColors.textSecondary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                          if (c.rationale != null)
                            const Icon(
                              Icons.chevron_right_rounded,
                              size: 18,
                              color: AppColors.textSecondary,
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      AnimatedProgressIndicator(
                        value: c.ratio,
                        color: c.ratio >= 0.75
                            ? AppColors.success
                            : c.ratio < 0.45
                            ? AppColors.warning
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    final insights = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (a.redacted)
          _list(
            'Details restricted',
            [
              'Detailed rationale is shared with matches when the founder keeps financials confidential.',
            ],
            AppColors.textSecondary,
            AppColors.incoming,
            Icons.lock_outline_rounded,
          ),
        if (a.strengths.isNotEmpty)
          _list(
            'Strengths',
            a.strengths,
            AppColors.success,
            AppColors.successSoft,
            Icons.trending_up_rounded,
          ),
        if (a.risks.isNotEmpty)
          _list(
            'Risk indicators',
            a.risks,
            AppColors.warning,
            AppColors.warningSoft,
            Icons.warning_amber_rounded,
          ),
        if (a.weaknesses.isNotEmpty)
          _list(
            'Areas to strengthen',
            a.weaknesses,
            AppColors.warning,
            AppColors.warningSoft,
            Icons.build_circle_outlined,
          ),
        if (a.recommendations.isNotEmpty)
          _list(
            'Improvement recommendations',
            a.recommendations,
            AppColors.primary,
            AppColors.lavender,
            Icons.lightbulb_outline_rounded,
          ),
        if (a.missingInformation.isNotEmpty)
          _list(
            'Missing information',
            a.missingInformation,
            AppColors.textSecondary,
            AppColors.incoming,
            Icons.help_outline_rounded,
          ),
        if (a.suggestedInvestorTypes.isNotEmpty)
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Suggested investor categories',
                  style: AppTypography.cardTitle,
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final t in a.suggestedInvestorTypes)
                      AppBadge(label: investorTypes[t] ?? t),
                  ],
                ),
              ],
            ),
          ),
        const SizedBox(height: 12),
        Text(a.disclaimer, style: AppTypography.caption),
      ],
    );

    if (context.isExpanded) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              children: [scoreCard, const SizedBox(height: 16), categories],
            ),
          ),
          const SizedBox(width: 20),
          Expanded(child: insights),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        scoreCard,
        const SizedBox(height: 16),
        categories,
        const SizedBox(height: 16),
        insights,
      ],
    );
  }

  Widget _whiteStat(String k, String v) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      children: [
        Text(v, style: AppTypography.section.copyWith(color: Colors.white)),
        Text(
          k,
          style: AppTypography.caption.copyWith(color: Colors.white70),
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );

  Widget _list(
    String title,
    List<String> items,
    Color color,
    Color bg,
    IconData icon,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Text(
                title,
                style: AppTypography.cardTitle.copyWith(fontSize: 16),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (final i in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 7),
                    child: Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      i,
                      style: AppTypography.secondary.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );

  void _showCategory(BuildContext context, AssessmentCategory c) {
    const sourceLabels = {
      'FOUNDER_REPORTED': 'Founder-reported',
      'VERIFIED': 'Verified',
      'MISSING': 'Missing',
      'AI_INTERPRETATION': 'AI interpretation',
    };
    const sourceColors = {
      'FOUNDER_REPORTED': AppColors.primary,
      'VERIFIED': AppColors.success,
      'MISSING': AppColors.warning,
      'AI_INTERPRETATION': AppColors.secondary,
    };
    AppBottomSheet.show(
      context,
      builder: (_) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
        children: [
          Text(c.label, style: AppTypography.section),
          const SizedBox(height: 6),
          Text(c.rationale ?? '', style: AppTypography.secondary),
          const SizedBox(height: 16),
          Text(
            'Evidence',
            style: AppTypography.cardTitle.copyWith(fontSize: 16),
          ),
          const SizedBox(height: 8),
          for (final e in c.evidence)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppBadge(
                    label: sourceLabels[e['source']] ?? '${e['source']}',
                    color: sourceColors[e['source']] ?? AppColors.primary,
                    dense: true,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${e['note']}',
                      style: AppTypography.secondary.copyWith(
                        color: AppColors.textPrimary,
                      ),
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

class _HistoryChart extends StatelessWidget {
  const _HistoryChart({
    required this.history,
    required this.selectedId,
    required this.onSelect,
  });
  final List<Assessment> history;
  final String selectedId;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final points = history.reversed
        .where((a) => a.overallScore != null)
        .toList();
    if (points.length < 2) {
      return Text(
        'Run more assessments to see your trend.',
        style: AppTypography.secondary,
      );
    }
    final desc = points
        .map((a) => '${Fmt.date(a.createdAt)}: ${a.overallScore}')
        .join(', ');
    return Semantics(
      label: 'Assessment score history. $desc',
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(12, 20, 20, 12),
        child: SizedBox(
          height: 200,
          child: LineChart(
            LineChartData(
              minY: 0,
              maxY: 100,
              gridData: FlGridData(
                drawVerticalLine: false,
                horizontalInterval: 25,
                getDrawingHorizontalLine: (_) =>
                    const FlLine(color: AppColors.border, strokeWidth: 1),
              ),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 32,
                    interval: 25,
                    getTitlesWidget: (v, _) =>
                        Text('${v.toInt()}', style: AppTypography.caption),
                  ),
                ),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    interval: 1,
                    getTitlesWidget: (v, _) {
                      final i = v.toInt();
                      if (i < 0 || i >= points.length || v != i) {
                        return const SizedBox.shrink();
                      }
                      final d = points[i].createdAt;
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          '${d.day}/${d.month}',
                          style: AppTypography.caption,
                        ),
                      );
                    },
                  ),
                ),
              ),
              lineTouchData: LineTouchData(
                touchCallback: (event, resp) {
                  final spot = resp?.lineBarSpots?.firstOrNull;
                  if (event is FlTapUpEvent && spot != null) {
                    onSelect(points[spot.x.toInt()].id);
                  }
                },
                touchTooltipData: LineTouchTooltipData(
                  getTooltipColor: (_) => AppColors.textPrimary,
                  getTooltipItems: (spots) => [
                    for (final s in spots)
                      LineTooltipItem(
                        '${s.y.toInt()}/100\n${Fmt.date(points[s.x.toInt()].createdAt)}',
                        AppTypography.caption.copyWith(color: Colors.white),
                      ),
                  ],
                ),
              ),
              lineBarsData: [
                LineChartBarData(
                  spots: [
                    for (var i = 0; i < points.length; i++)
                      FlSpot(i.toDouble(), points[i].overallScore!.toDouble()),
                  ],
                  isCurved: true,
                  preventCurveOverShooting: true,
                  gradient: primaryGradient,
                  barWidth: 4,
                  dotData: FlDotData(
                    getDotPainter: (s, _, _, i) => FlDotCirclePainter(
                      radius: points[i].id == selectedId ? 7 : 4,
                      color: Colors.white,
                      strokeWidth: 3,
                      strokeColor: AppColors.primary,
                    ),
                  ),
                  belowBarData: BarAreaData(
                    show: true,
                    gradient: LinearGradient(
                      colors: [
                        AppColors.primary.withValues(alpha: 0.18),
                        AppColors.primary.withValues(alpha: 0),
                      ],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                ),
              ],
            ),
            duration: const Duration(milliseconds: 500),
          ),
        ),
      ),
    );
  }
}

class _InvestorRecommendations extends ConsumerWidget {
  const _InvestorRecommendations({required this.startupId});
  final String startupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recs = ref.watch(investorRecsProvider(startupId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(
          'Investor recommendations',
          subtitle:
              'Investors whose stated preferences align with your startup',
        ),
        recs.when(
          data: (list) => list.isEmpty
              ? Text(
                  'No eligible investors yet. Try broadening your profile or check back later.',
                  style: AppTypography.secondary,
                )
              : Column(
                  children: [
                    for (final r in list)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: AppCard(
                          padding: const EdgeInsets.all(14),
                          onTap: () => context.push('/profile/${r['userId']}'),
                          child: Row(
                            children: [
                              AppAvatar(
                                name: r['fullName'] as String,
                                url: r['avatarUrl'] as String?,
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
                                            r['fullName'] as String,
                                            style: AppTypography.bodyStrong,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (r['isDemo'] == true)
                                          const Padding(
                                            padding: EdgeInsets.only(left: 6),
                                            child: DemoBadge(),
                                          ),
                                      ],
                                    ),
                                    Text(
                                      (r['reasons'] as List).isEmpty
                                          ? (r['firmName'] as String? ?? '')
                                          : (r['reasons'] as List).first
                                                as String,
                                      style: AppTypography.caption,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              AppBadge(
                                label: '${r['score']}%',
                                icon: Icons.auto_awesome_rounded,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
          loading: () => const AppLoadingSkeleton(count: 3, height: 64),
          error: (e, _) => AppErrorState(
            error: e,
            onRetry: () => ref.invalidate(investorRecsProvider(startupId)),
          ),
        ),
      ],
    );
  }
}

class MethodologySheet extends StatelessWidget {
  const MethodologySheet({super.key});
  static Future<void> show(BuildContext context) =>
      AppBottomSheet.show(context, builder: (_) => const MethodologySheet());

  @override
  Widget build(BuildContext context) {
    const rows = [
      ('Problem & solution clarity', 15),
      ('Market opportunity', 20),
      ('Traction & customer validation', 20),
      ('Business model quality', 15),
      ('Competitive differentiation', 10),
      ('Team & execution readiness', 10),
      ('Financial sustainability', 10),
    ];
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
      children: [
        Text('How AI assessments work', style: AppTypography.section),
        const SizedBox(height: 8),
        Text(
          'A transparent rubric scores the information in your profile. Every point is explained, and the same input always gives the same score.',
          style: AppTypography.secondary,
        ),
        const SizedBox(height: 16),
        for (final r in rows)
          InfoRow(
            icon: Icons.check_circle_outline_rounded,
            label: r.$1,
            value: '${r.$2} pts',
          ),
        const SizedBox(height: 12),
        Text(
          '• Scores are relative to your stage — idea-stage startups are not penalised for having no revenue.\n'
          '• Evidence is labelled as founder-reported, verified, missing or AI interpretation.\n'
          '• Without essential information no overall score is given.\n'
          '• Stars: 85+ ★5 · 70+ ★4 · 55+ ★3 · 40+ ★2 · below 40 ★1.\n'
          '• Weights are product heuristics, not validated success probabilities. The score does not predict success and is not investment advice.',
          style: AppTypography.secondary.copyWith(
            color: AppColors.textPrimary,
            height: 1.6,
          ),
        ),
      ],
    );
  }
}
