import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/providers.dart';
import '../../../core/utilities/format.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../shared/models/models.dart';

final comparisonProvider = FutureProvider.autoDispose.family<Json, String>(
  (ref, ids) => ref
      .watch(apiClientProvider)
      .get<Json>('/comparison', query: {'startupIds': ids}),
);

/// Side-by-side comparison of up to three startups (horizontal scroll on phones).
/// Missing or confidential data is shown explicitly; the best value per row is highlighted.
class ComparisonScreen extends ConsumerWidget {
  const ComparisonScreen({super.key, required this.ids});
  final String ids;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Opened without a selection (refresh, bookmark, deep link): guide back to the pipeline
    // instead of sending an invalid request and showing the raw validation error.
    if (ids.split(',').where((s) => s.trim().isNotEmpty).length < 2) {
      return Scaffold(
        appBar: AppBar(title: const Text('Compare startups')),
        body: AppEmptyState(
          icon: Icons.compare_arrows_rounded,
          title: 'Pick startups to compare',
          message: 'Select 2–3 startups in your pipeline, then tap Compare.',
          actionLabel: 'Open pipeline',
          onAction: () => context.go('/pipeline'),
        ),
      );
    }
    final v = ref.watch(comparisonProvider(ids));
    return Scaffold(
      appBar: AppBar(title: const Text('Compare startups')),
      body: AsyncView<Json>(
        value: v,
        onRetry: () => ref.invalidate(comparisonProvider(ids)),
        data: (data) {
          final items = (data['items'] as List).cast<Json>();
          String? metric(Json s, String k, String Function(num) f) {
            if (s['financialsHidden'] == true) return null;
            final m = s['metrics'] as Json?;
            final x = m?[k] as num?;
            return x == null ? '' : f(x);
          }

          final rows = <(String, List<String?>, List<num?>?)>[
            (
              'Industry',
              [for (final s in items) (s['industries'] as List).join(', ')],
              null,
            ),
            (
              'Funding stage',
              [for (final s in items) fundingStages[s['stage']] ?? ''],
              null,
            ),
            (
              'Funding required',
              [
                for (final s in items)
                  Fmt.money(
                    s['fundingRequired'] as num?,
                    s['currency'] as String,
                  ),
              ],
              null,
            ),
            (
              'Business model',
              [for (final s in items) s['businessModel'] as String? ?? ''],
              null,
            ),
            (
              'Product maturity',
              [
                for (final s in items)
                  productStatuses[s['productStatus']] ?? '',
              ],
              null,
            ),
            (
              'Team size',
              [for (final s in items) s['teamSize']?.toString() ?? ''],
              [for (final s in items) s['teamSize'] as num?],
            ),
            (
              'Monthly revenue',
              [
                for (final s in items)
                  metric(
                    s,
                    'mrr',
                    (x) => Fmt.money(x, s['currency'] as String),
                  ),
              ],
              [for (final s in items) (s['metrics'] as Json?)?['mrr'] as num?],
            ),
            (
              'Customer growth',
              [
                for (final s in items)
                  metric(s, 'customerGrowthPct', (x) => '$x% MoM'),
              ],
              [
                for (final s in items)
                  (s['metrics'] as Json?)?['customerGrowthPct'] as num?,
              ],
            ),
            (
              'AI assessment',
              [
                for (final s in items)
                  (s['assessment'] as Json?)?['score'] == null
                      ? ''
                      : '${(s['assessment'] as Json)['score']}/100',
              ],
              [
                for (final s in items)
                  (s['assessment'] as Json?)?['score'] as num?,
              ],
            ),
            (
              'Evidence completeness',
              [
                for (final s in items)
                  (s['assessment'] as Json?)?['evidenceCompleteness'] == null
                      ? ''
                      : '${(s['assessment'] as Json)['evidenceCompleteness']}%',
              ],
              [
                for (final s in items)
                  (s['assessment'] as Json?)?['evidenceCompleteness'] as num?,
              ],
            ),
            (
              'Compatibility',
              [
                for (final s in items)
                  (s['compatibility'] as Json?)?['score'] == null
                      ? ''
                      : '${(s['compatibility'] as Json)['score']}%',
              ],
              [
                for (final s in items)
                  (s['compatibility'] as Json?)?['score'] as num?,
              ],
            ),
            (
              'Identified risks',
              [
                for (final s in items)
                  s['financialsHidden'] == true
                      ? null
                      : (((s['assessment'] as Json?)?['risks'] as List?)?.join(
                              '\n',
                            ) ??
                            ''),
              ],
              null,
            ),
          ];
          const colW = 220.0, labelW = 150.0;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const SizedBox(width: labelW),
                        for (final s in items)
                          SizedBox(
                            width: colW,
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: Column(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(16),
                                    child: SizedBox.square(
                                      dimension: 56,
                                      child: AppNetworkImage(
                                        url: s['logoUrl'] as String?,
                                        fallback: Container(
                                          color: AppColors.lavender,
                                          child: const Icon(
                                            Icons.business_rounded,
                                            color: AppColors.primary,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    s['name'] as String,
                                    style: AppTypography.cardTitle,
                                    textAlign: TextAlign.center,
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                    for (final r in rows)
                      Container(
                        decoration: const BoxDecoration(
                          border: Border(
                            top: BorderSide(color: AppColors.border),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: labelW,
                              child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Text(
                                  r.$1,
                                  style: AppTypography.caption.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                            for (var i = 0; i < items.length; i++)
                              SizedBox(
                                width: colW,
                                child: Container(
                                  margin: const EdgeInsets.all(4),
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    color: _isBest(r.$3, i)
                                        ? AppColors.successSoft
                                        : null,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    r.$2[i] == null
                                        ? '🔒 Confidential'
                                        : (r.$2[i]!.isEmpty
                                              ? 'Not provided'
                                              : r.$2[i]!),
                                    style: AppTypography.secondary.copyWith(
                                      color: r.$2[i] == null || r.$2[i]!.isEmpty
                                          ? AppColors.textSecondary
                                          : AppColors.textPrimary,
                                      fontStyle: r.$2[i]?.isEmpty ?? true
                                          ? FontStyle.italic
                                          : null,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.lavender,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  '${data['disclaimer']} Highlighted cells show the highest value in a row, not a recommendation.',
                  style: AppTypography.caption.copyWith(
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  bool _isBest(List<num?>? values, int i) {
    if (values == null) return false;
    final present = values.whereType<num>().toList();
    if (present.length < 2 || values[i] == null) return false;
    final max = present.reduce((a, b) => a > b ? a : b);
    return values[i] == max && present.where((v) => v == max).length == 1;
  }
}
