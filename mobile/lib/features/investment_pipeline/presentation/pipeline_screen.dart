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
import '../../../core/widgets/surfaces.dart';
import '../../../shared/models/models.dart';

const pipelineStages = {
  'DISCOVERED': 'Discovered',
  'SHORTLISTED': 'Shortlisted',
  'MATCHED': 'Matched',
  'INITIAL_MEETING': 'Initial Meeting',
  'DUE_DILIGENCE': 'Due Diligence',
  'UNDER_EVALUATION': 'Under Evaluation',
  'INVESTMENT_INTEREST': 'Investment Interest',
  'CLOSED': 'Closed',
  'PASSED': 'Passed',
};

final pipelineProvider = FutureProvider.autoDispose<List<Json>>(
  (ref) async =>
      (await ref.watch(apiClientProvider).get<List<dynamic>>('/pipeline'))
          .cast<Json>(),
);

/// Investor-only deal pipeline. Manages discussions only — no funds are transferred
/// and a stage change does not represent a legally completed investment.
class PipelineScreen extends ConsumerStatefulWidget {
  const PipelineScreen({super.key});
  @override
  ConsumerState<PipelineScreen> createState() => _PipelineScreenState();
}

class _PipelineScreenState extends ConsumerState<PipelineScreen> {
  final _compare = <String>{};

  Future<void> _move(Json e, String stage) async {
    try {
      await ref
          .read(apiClientProvider)
          .patch<dynamic>('/pipeline/${e['id']}', data: {'stage': stage});
      ref.invalidate(pipelineProvider);
    } catch (err) {
      if (mounted) AppSnackbar.error(context, err);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = ref.watch(pipelineProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Investment Pipeline')),
      floatingActionButton: _compare.length >= 2
          ? FloatingActionButton.extended(
              onPressed: () =>
                  context.push('/compare?ids=${_compare.join(',')}'),
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.compare_arrows_rounded),
              label: Text('Compare ${_compare.length}'),
            )
          : null,
      body: AsyncView<List<Json>>(
        value: v,
        onRetry: () => ref.invalidate(pipelineProvider),
        data: (list) {
          if (list.isEmpty) {
            return AppEmptyState(
              icon: Icons.view_kanban_outlined,
              title: 'Your pipeline is empty',
              message:
                  'Startups you swipe on, shortlist or match with are tracked here automatically.',
              actionLabel: 'Discover Startups',
              onAction: () => context.go('/discover'),
            );
          }
          final note = Padding(
            padding: EdgeInsets.fromLTRB(context.hPad, 4, context.hPad, 8),
            child: Text(
              'Select up to 3 startups to compare. Stages track your discussions only — they do not represent a completed investment.',
              style: AppTypography.caption,
            ),
          );
          if (!context.isCompact) {
            // Kanban board for tablet/desktop.
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                note,
                Expanded(
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: EdgeInsets.symmetric(horizontal: context.hPad),
                    children: [
                      for (final s in pipelineStages.entries)
                        Container(
                          width: 290,
                          margin: const EdgeInsets.only(right: 14, bottom: 16),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppColors.lavender.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(AppRadius.card),
                          ),
                          child: DragTarget<Json>(
                            onAcceptWithDetails: (d) => _move(d.data, s.key),
                            builder: (ctx, cand, _) => Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      s.value,
                                      style: AppTypography.bodyStrong,
                                    ),
                                    const Spacer(),
                                    AppBadge(
                                      label:
                                          '${list.where((e) => e['stage'] == s.key).length}',
                                      dense: true,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Expanded(
                                  child: Container(
                                    decoration: BoxDecoration(
                                      border: cand.isNotEmpty
                                          ? Border.all(
                                              color: AppColors.primary,
                                              width: 2,
                                            )
                                          : null,
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: ListView(
                                      children: [
                                        for (final e in list.where(
                                          (e) => e['stage'] == s.key,
                                        ))
                                          Padding(
                                            padding: const EdgeInsets.only(
                                              bottom: 10,
                                            ),
                                            child: Draggable<Json>(
                                              data: e,
                                              feedback: SizedBox(
                                                width: 266,
                                                child: Material(
                                                  color: Colors.transparent,
                                                  child: _PipelineCard(
                                                    entry: e,
                                                    selected: false,
                                                  ),
                                                ),
                                              ),
                                              childWhenDragging: Opacity(
                                                opacity: 0.4,
                                                child: _PipelineCard(
                                                  entry: e,
                                                  selected: false,
                                                ),
                                              ),
                                              child: _PipelineCard(
                                                entry: e,
                                                selected: _compare.contains(
                                                  (e['startup'] as Json)['id'],
                                                ),
                                                onSelect: () => _toggle(e),
                                                onMove: (st) => _move(e, st),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
          }
          return ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, 120),
            children: [
              note,
              for (final s in pipelineStages.entries)
                if (list.any((e) => e['stage'] == s.key)) ...[
                  Padding(
                    padding: EdgeInsets.fromLTRB(
                      context.hPad,
                      12,
                      context.hPad,
                      8,
                    ),
                    child: Text(
                      '${s.value} · ${list.where((e) => e['stage'] == s.key).length}',
                      style: AppTypography.cardTitle,
                    ),
                  ),
                  for (final e in list.where((e) => e['stage'] == s.key))
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        context.hPad,
                        0,
                        context.hPad,
                        10,
                      ),
                      child: _PipelineCard(
                        entry: e,
                        selected: _compare.contains(
                          (e['startup'] as Json)['id'],
                        ),
                        onSelect: () => _toggle(e),
                        onMove: (st) => _move(e, st),
                      ),
                    ),
                ],
            ],
          );
        },
      ),
    );
  }

  void _toggle(Json e) {
    final id = (e['startup'] as Json)['id'] as String;
    setState(() {
      if (!_compare.remove(id)) {
        if (_compare.length >= 3) {
          AppSnackbar.show(context, 'You can compare up to 3 startups');
        } else {
          _compare.add(id);
        }
      }
    });
  }
}

class _PipelineCard extends ConsumerWidget {
  const _PipelineCard({
    required this.entry,
    required this.selected,
    this.onSelect,
    this.onMove,
  });
  final Json entry;
  final bool selected;
  final VoidCallback? onSelect;
  final ValueChanged<String>? onMove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = entry['startup'] as Json;
    final a = s['latestAssessment'] as Json?;
    final owner = s['owner'] as Json;
    return AppCard(
      padding: const EdgeInsets.all(14),
      borderColor: selected ? AppColors.primary : AppColors.border,
      onTap: () => _openNotes(context, ref),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox.square(
                  dimension: 40,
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
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s['name'] as String, style: AppTypography.bodyStrong),
                    Text(
                      owner['fullName'] as String,
                      style: AppTypography.caption,
                    ),
                  ],
                ),
              ),
              if (onSelect != null)
                Checkbox(
                  value: selected,
                  onChanged: (_) => onSelect!(),
                  activeColor: AppColors.primary,
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              FundingStageBadge(stage: s['stage'] as String?),
              AppBadge(
                label: Fmt.money(
                  s['fundingRequired'] as num?,
                  s['currency'] as String? ?? 'INR',
                ),
                dense: true,
                color: AppColors.textSecondary,
                background: AppColors.incoming,
              ),
              if (a?['overallScore'] != null)
                AppBadge(
                  label: 'AI ${a!['overallScore']}/100',
                  dense: true,
                  icon: Icons.auto_awesome_rounded,
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Icon(
                Icons.sticky_note_2_outlined,
                size: 14,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 4),
              Text(
                '${entry['noteCount']} private note${entry['noteCount'] == 1 ? '' : 's'}',
                style: AppTypography.caption,
              ),
              if (entry['reminderAt'] != null) ...[
                const SizedBox(width: 10),
                const Icon(
                  Icons.alarm_rounded,
                  size: 14,
                  color: AppColors.warning,
                ),
                const SizedBox(width: 4),
                Text(
                  Fmt.date(
                    DateTime.parse(entry['reminderAt'] as String).toLocal(),
                  ),
                  style: AppTypography.caption,
                ),
              ],
              const Spacer(),
              if (onMove != null)
                PopupMenuButton<String>(
                  tooltip: 'Move to stage',
                  icon: const Icon(Icons.swap_horiz_rounded, size: 20),
                  onSelected: onMove,
                  itemBuilder: (_) => [
                    for (final st in pipelineStages.entries)
                      CheckedPopupMenuItem(
                        value: st.key,
                        checked: st.key == entry['stage'],
                        child: Text(st.value),
                      ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _openNotes(BuildContext context, WidgetRef ref) =>
      AppBottomSheet.show(context, builder: (_) => _NotesSheet(entry: entry));
}

class _NotesSheet extends ConsumerStatefulWidget {
  const _NotesSheet({required this.entry});
  final Json entry;
  @override
  ConsumerState<_NotesSheet> createState() => _NotesSheetState();
}

class _NotesSheetState extends ConsumerState<_NotesSheet> {
  final _c = TextEditingController();
  List<Json>? _notes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final r = await ref
        .read(apiClientProvider)
        .get<List<dynamic>>('/pipeline/${widget.entry['id']}/notes');
    if (mounted) setState(() => _notes = r.cast<Json>());
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.entry['startup'] as Json;
    final api = ref.read(apiClientProvider);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(s['name'] as String, style: AppTypography.section),
          Text(
            'Private notes — only you can see these.',
            style: AppTypography.caption,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: AppSecondaryButton(
                  label: 'View profile',
                  icon: Icons.person_outline,
                  onPressed: () => context.push('/profile/${s['ownerId']}'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppSecondaryButton(
                  label: widget.entry['reminderAt'] == null
                      ? 'Set reminder'
                      : 'Change reminder',
                  icon: Icons.alarm_add_rounded,
                  onPressed: () async {
                    final d = await showDatePicker(
                      context: context,
                      firstDate: DateTime.now(),
                      lastDate: DateTime.now().add(const Duration(days: 365)),
                    );
                    if (d == null) return;
                    await api.patch<dynamic>(
                      '/pipeline/${widget.entry['id']}',
                      data: {'reminderAt': d.toUtc().toIso8601String()},
                    );
                    ref.invalidate(pipelineProvider);
                    if (context.mounted) {
                      AppSnackbar.show(
                        context,
                        'Reminder set for ${Fmt.date(d)}',
                        success: true,
                      );
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _c,
            maxLines: 3,
            decoration: const InputDecoration(hintText: 'Add a private note…'),
          ),
          const SizedBox(height: 8),
          AppPrimaryButton(
            label: 'Save note',
            onPressed: () async {
              if (_c.text.trim().isEmpty) return;
              await api.post<dynamic>(
                '/pipeline/${widget.entry['id']}/notes',
                data: {'body': _c.text.trim()},
              );
              _c.clear();
              ref.invalidate(pipelineProvider);
              _load();
            },
          ),
          const SizedBox(height: 12),
          if (_notes == null)
            const AppLoadingSkeleton(height: 50, count: 2)
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final n in _notes!)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(n['body'] as String),
                      subtitle: Text(
                        Fmt.dateTime(
                          DateTime.parse(n['createdAt'] as String).toLocal(),
                        ),
                      ),
                      trailing: IconButton(
                        tooltip: 'Delete note',
                        icon: const Icon(Icons.delete_outline_rounded),
                        onPressed: () async {
                          await api.delete<dynamic>(
                            '/pipeline/${widget.entry['id']}/notes/${n['id']}',
                          );
                          ref.invalidate(pipelineProvider);
                          _load();
                        },
                      ),
                    ),
                ],
              ),
            ),
          TextButton(
            onPressed: () async {
              await api.delete<dynamic>('/pipeline/${widget.entry['id']}');
              ref.invalidate(pipelineProvider);
              if (context.mounted) Navigator.pop(context);
            },
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Remove from pipeline'),
          ),
        ],
      ),
    );
  }
}
