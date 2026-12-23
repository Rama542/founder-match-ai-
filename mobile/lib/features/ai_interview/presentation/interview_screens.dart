import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/networking/api_exception.dart';
import '../../../core/providers.dart';
import '../../../core/responsive/responsive.dart';
import '../../../core/utilities/format.dart';
import '../../../core/widgets/ai_widgets.dart';
import '../../../core/widgets/buttons.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../shared/models/models.dart';
import '../data/interview_models.dart';

final interviewListProvider = FutureProvider.autoDispose<List<Json>>(
  (ref) async => ((await ref.watch(apiClientProvider).get<List>('/interviews')))
      .whereType<Json>()
      .toList(),
);

final interviewProvider = FutureProvider.autoDispose.family<Interview, String>(
  (ref, id) async => Interview.fromJson(
    await ref.watch(apiClientProvider).get<Json>('/interviews/$id'),
  ),
);

const _topicLabels = [
  'Problem',
  'Target customer',
  'Solution',
  'Market size',
  'Traction',
  'Business model',
  'Competition',
  'Team',
  'Fundraising',
];

Color _scoreColor(double ratio) => ratio >= 0.7
    ? AppColors.success
    : ratio >= 0.5
    ? AppColors.primary
    : AppColors.warning;

/// `/ai/interview`: what the interview is, start or resume it, and past reports.
class InterviewHomeScreen extends ConsumerStatefulWidget {
  const InterviewHomeScreen({super.key});
  @override
  ConsumerState<InterviewHomeScreen> createState() =>
      _InterviewHomeScreenState();
}

class _InterviewHomeScreenState extends ConsumerState<InterviewHomeScreen> {
  bool _starting = false;

  Future<void> _start() async {
    setState(() => _starting = true);
    try {
      final j = await ref.read(apiClientProvider).post<Json>('/interviews');
      if (!mounted) return;
      ref.invalidate(interviewListProvider);
      context.push('/ai/interview/${j['id']}');
    } catch (e) {
      if (mounted) {
        AppSnackbar.show(context, ApiException.from(e).message, error: true);
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(interviewListProvider);
    final open = list.value?.any((i) => i['status'] == 'IN_PROGRESS') ?? false;
    return Scaffold(
      appBar: AppBar(title: const Text('AI Founder Interview')),
      body: RefreshIndicator(
        onRefresh: () async => ref.invalidate(interviewListProvider),
        child: ListView(
          padding: EdgeInsets.symmetric(
            horizontal: context.hPad,
            vertical: AppSpacing.md,
          ),
          children: [
            MaxWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _IntroCard(
                    starting: _starting,
                    resume: open,
                    onStart: _start,
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Text('Your interviews', style: AppTypography.section),
                  const SizedBox(height: AppSpacing.sm),
                  AsyncView<List<Json>>(
                    value: list,
                    onRetry: () => ref.invalidate(interviewListProvider),
                    loading: const AppLoadingSkeleton(height: 72, count: 2),
                    data: (rows) => rows.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: AppSpacing.lg,
                            ),
                            child: Text(
                              'No interviews yet. Your reports will appear here.',
                              style: AppTypography.secondary,
                              textAlign: TextAlign.center,
                            ),
                          )
                        : Column(
                            children: [
                              for (final r in rows) _InterviewRow(row: r),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IntroCard extends StatelessWidget {
  const _IntroCard({
    required this.starting,
    required this.resume,
    required this.onStart,
  });
  final bool starting, resume;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        gradient: primaryGradient,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.record_voice_over_rounded,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  'Practise the investor interview',
                  style: AppTypography.cardTitle.copyWith(color: Colors.white),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'An AI interviewer asks the 9 questions early-stage investors ask, '
            'follows up when an answer is vague, and scores how clearly and '
            'specifically you answered. About 10 minutes.',
            style: AppTypography.body.copyWith(
              color: Colors.white.withValues(alpha: 0.92),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final t in _topicLabels)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(AppRadius.chip),
                  ),
                  child: Text(
                    t,
                    style: AppTypography.caption.copyWith(color: Colors.white),
                  ),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppColors.primary,
                minimumSize: const Size.fromHeight(52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.button),
                ),
              ),
              onPressed: starting ? null : onStart,
              icon: starting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(resume ? Icons.play_arrow_rounded : Icons.mic_rounded),
              label: Text(
                resume ? 'Resume interview' : 'Start interview',
                style: AppTypography.button,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InterviewRow extends StatelessWidget {
  const _InterviewRow({required this.row});
  final Json row;
  @override
  Widget build(BuildContext context) {
    final done = row['status'] == 'COMPLETED';
    final score = row['overallScore'] as int?;
    final created = DateTime.tryParse(row['createdAt'] as String? ?? '');
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: AppCard(
        padding: const EdgeInsets.all(AppSpacing.md),
        onTap: () => context.push('/ai/interview/${row['id']}'),
        child: Row(
          children: [
            done && score != null
                ? AIScoreRing(score: score, size: 48, stroke: 5)
                : const SizedBox(
                    width: 48,
                    height: 48,
                    child: Icon(
                      Icons.hourglass_top_rounded,
                      color: AppColors.primary,
                    ),
                  ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    done
                        ? (row['label'] as String? ?? 'Completed')
                        : 'In progress',
                    style: AppTypography.bodyStrong,
                  ),
                  if (created != null)
                    Text(
                      Fmt.date(created.toLocal()),
                      style: AppTypography.caption,
                    ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

/// `/ai/interview/:id`: the live interview, or its report once complete.
class InterviewScreen extends ConsumerWidget {
  const InterviewScreen({super.key, required this.id});
  final String id;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(interviewProvider(id));
    return Scaffold(
      appBar: AppBar(
        title: Text(
          value.value?.completed == true ? 'Interview report' : 'AI Interview',
        ),
      ),
      body: AsyncView<Interview>(
        value: value,
        onRetry: () => ref.invalidate(interviewProvider(id)),
        data: (i) => i.completed
            ? InterviewReportView(interview: i)
            : _LiveInterview(initial: i),
      ),
    );
  }
}

class _LiveInterview extends ConsumerStatefulWidget {
  const _LiveInterview({required this.initial});
  final Interview initial;
  @override
  ConsumerState<_LiveInterview> createState() => _LiveInterviewState();
}

class _LiveInterviewState extends ConsumerState<_LiveInterview> {
  late Interview _i = widget.initial;
  final _answer = TextEditingController();
  final _scroll = ScrollController();
  bool _sending = false;

  @override
  void dispose() {
    _answer.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send({bool skip = false}) async {
    final text = _answer.text.trim();
    if (!skip && text.isEmpty) return;
    setState(() => _sending = true);
    try {
      final j = await ref
          .read(apiClientProvider)
          .post<Json>(
            '/interviews/${_i.id}/answer',
            data: skip ? {'skip': true} : {'answer': text},
          );
      if (!mounted) return;
      final next = Interview.fromJson(j);
      _answer.clear();
      if (next.completed) {
        ref.invalidate(interviewListProvider);
        ref.invalidate(interviewProvider(_i.id));
        return;
      }
      setState(() => _i = next);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) {
          _scroll.animateTo(
            _scroll.position.maxScrollExtent,
            duration: AppDurations.fast,
            curve: Curves.easeOut,
          );
        }
      });
    } catch (e) {
      if (mounted) {
        AppSnackbar.show(context, ApiException.from(e).message, error: true);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _i.currentQuestion;
    return Column(
      children: [
        _ProgressHeader(interview: _i),
        Expanded(
          child: ListView(
            controller: _scroll,
            padding: EdgeInsets.symmetric(
              horizontal: context.hPad,
              vertical: AppSpacing.md,
            ),
            children: [
              MaxWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final t in _i.history) ...[
                      _QuestionBubble(text: t.question, followUp: t.followUp),
                      _AnswerBubble(turn: t),
                    ],
                    if (q != null) ...[
                      _QuestionBubble(text: q.text, followUp: q.followUp),
                      Padding(
                        padding: const EdgeInsets.only(left: 48, top: 2),
                        child: Text(
                          'Tip: ${q.hint}',
                          style: AppTypography.caption,
                        ),
                      ),
                    ],
                    if (_sending)
                      const Padding(
                        padding: EdgeInsets.only(left: 48, top: AppSpacing.sm),
                        child: _Thinking(),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (q != null)
          _Composer(
            controller: _answer,
            sending: _sending,
            onSend: () => _send(),
            onSkip: () => _send(skip: true),
          ),
      ],
    );
  }
}

class _ProgressHeader extends StatelessWidget {
  const _ProgressHeader({required this.interview});
  final Interview interview;
  @override
  Widget build(BuildContext context) {
    final q = interview.currentQuestion;
    return Container(
      color: AppColors.surface,
      padding: EdgeInsets.fromLTRB(
        context.hPad,
        AppSpacing.sm,
        context.hPad,
        AppSpacing.sm,
      ),
      child: MaxWidth(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    q == null ? 'Wrapping up' : 'Topic: ${q.label}',
                    style: AppTypography.bodyStrong,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '${interview.answeredTopics} of ${interview.totalTopics} topics',
                  style: AppTypography.caption,
                ),
              ],
            ),
            const SizedBox(height: 6),
            AnimatedProgressIndicator(value: interview.progress, height: 6),
          ],
        ),
      ),
    );
  }
}

class _QuestionBubble extends StatelessWidget {
  const _QuestionBubble({required this.text, required this.followUp});
  final String text;
  final bool followUp;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.md),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: const BoxDecoration(
            gradient: primaryGradient,
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.auto_awesome_rounded,
            color: Colors.white,
            size: 18,
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.lavender,
              borderRadius: const BorderRadius.only(
                topRight: Radius.circular(18),
                bottomLeft: Radius.circular(18),
                bottomRight: Radius.circular(18),
                topLeft: Radius.circular(4),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (followUp)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      'FOLLOW-UP',
                      style: AppTypography.caption.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 11,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                Text(text, style: AppTypography.body),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

class _AnswerBubble extends StatelessWidget {
  const _AnswerBubble({required this.turn});
  final InterviewTurn turn;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.sm, left: 48),
    child: Align(
      alignment: Alignment.centerRight,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: turn.skipped ? AppColors.incoming : AppColors.primary,
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(18),
            bottomLeft: Radius.circular(18),
            bottomRight: Radius.circular(18),
            topRight: Radius.circular(4),
          ),
        ),
        child: Text(
          turn.skipped ? 'Skipped' : turn.answer ?? '',
          style: AppTypography.body.copyWith(
            color: turn.skipped ? AppColors.textSecondary : Colors.white,
            fontStyle: turn.skipped ? FontStyle.italic : null,
          ),
        ),
      ),
    ),
  );
}

class _Thinking extends StatelessWidget {
  const _Thinking();
  @override
  Widget build(BuildContext context) => Row(
    children: [
      const SizedBox(
        width: 14,
        height: 14,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
      const SizedBox(width: 8),
      Text('Interviewer is reading your answer…', style: AppTypography.caption),
    ],
  );
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.sending,
    required this.onSend,
    required this.onSkip,
  });
  final TextEditingController controller;
  final bool sending;
  final VoidCallback onSend, onSkip;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    elevation: 8,
    child: SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          context.hPad,
          AppSpacing.sm,
          context.hPad,
          AppSpacing.sm,
        ),
        child: MaxWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                enabled: !sending,
                minLines: 2,
                maxLines: 6,
                maxLength: 5000,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'Type your answer…',
                  counterText: '',
                ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  TextButton(
                    onPressed: sending ? null : onSkip,
                    child: const Text('Skip question'),
                  ),
                  const Spacer(),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: controller,
                    builder: (_, v, _) => AppPrimaryButton(
                      label: 'Send answer',
                      icon: Icons.send_rounded,
                      expand: false,
                      height: 48,
                      loading: sending,
                      onPressed: v.text.trim().isEmpty || sending
                          ? null
                          : onSend,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Report for a completed interview: overall score, per-topic feedback, next steps.
class InterviewReportView extends ConsumerStatefulWidget {
  const InterviewReportView({super.key, required this.interview});
  final Interview interview;
  @override
  ConsumerState<InterviewReportView> createState() =>
      _InterviewReportViewState();
}

class _InterviewReportViewState extends ConsumerState<InterviewReportView> {
  bool _showTranscript = false;
  bool _applying = false;

  Future<void> _apply() async {
    final i = widget.interview;
    final selected = await showDialog<Set<String>>(
      context: context,
      builder: (_) => _ApplyDialog(topics: i.applicableTopics),
    );
    if (selected == null || selected.isEmpty || !mounted) return;
    setState(() => _applying = true);
    try {
      final r = await ref
          .read(apiClientProvider)
          .post<Json>(
            '/interviews/${i.id}/apply',
            data: {'topics': selected.toList()},
          );
      if (!mounted) return;
      final n = (r['updatedFields'] as List?)?.length ?? 0;
      AppSnackbar.show(
        context,
        'Updated $n field${n == 1 ? '' : 's'} on your startup profile.',
        success: true,
      );
      ref.invalidate(interviewProvider(i.id));
    } catch (e) {
      if (mounted) {
        AppSnackbar.show(context, ApiException.from(e).message, error: true);
      }
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final i = widget.interview;
    final r = i.report;
    if (r == null) {
      return const AppEmptyState(
        icon: Icons.hourglass_empty_rounded,
        title: 'Report not available',
        message: 'This interview finished without a report. Start a new one.',
      );
    }
    final wide = !context.isCompact;
    final score = Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        gradient: primaryGradient,
        borderRadius: BorderRadius.circular(AppRadius.card),
      ),
      child: Column(
        children: [
          AIScoreRing(score: r.overallScore, size: 150, onDark: true),
          const SizedBox(height: AppSpacing.sm),
          Text(
            r.label,
            style: AppTypography.cardTitle.copyWith(color: Colors.white),
          ),
          const SizedBox(height: 6),
          Text(
            r.summary,
            textAlign: TextAlign.center,
            style: AppTypography.secondary.copyWith(
              color: Colors.white.withValues(alpha: 0.92),
            ),
          ),
        ],
      ),
    );
    final topics = AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Answer by answer', style: AppTypography.cardTitle),
          const SizedBox(height: AppSpacing.sm),
          for (final t in r.topics) _TopicTile(t: t),
        ],
      ),
    );
    final lists = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (r.strengths.isNotEmpty)
          _BulletCard(
            title: 'Strengths',
            icon: Icons.trending_up_rounded,
            color: AppColors.success,
            background: AppColors.successSoft,
            items: r.strengths,
          ),
        if (r.improvements.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          _BulletCard(
            title: 'Before your next investor meeting',
            icon: Icons.lightbulb_outline_rounded,
            color: AppColors.primary,
            background: AppColors.lavender,
            items: r.improvements,
          ),
        ],
        const SizedBox(height: AppSpacing.md),
        AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Use your answers', style: AppTypography.cardTitle),
              const SizedBox(height: 6),
              Text(
                i.applied
                    ? 'Your answers were copied to your startup profile. Run an AI assessment to see the effect.'
                    : 'Copy your answers into your startup profile, then run an AI assessment on the updated profile.',
                style: AppTypography.secondary,
              ),
              const SizedBox(height: AppSpacing.md),
              if (i.applicableTopics.isNotEmpty)
                AppSecondaryButton(
                  label: i.applied
                      ? 'Apply answers again'
                      : 'Apply answers to profile',
                  icon: Icons.drive_file_rename_outline_rounded,
                  loading: _applying,
                  onPressed: _applying ? null : _apply,
                ),
              const SizedBox(height: AppSpacing.sm),
              AppSecondaryButton(
                label: 'Open AI assessment',
                icon: Icons.auto_awesome_outlined,
                onPressed: () => context.push('/ai/dashboard'),
              ),
              const SizedBox(height: AppSpacing.sm),
              AppPrimaryButton(
                label: 'Practise again',
                icon: Icons.replay_rounded,
                onPressed: () async {
                  try {
                    final j = await ref
                        .read(apiClientProvider)
                        .post<Json>('/interviews');
                    if (context.mounted) {
                      ref.invalidate(interviewListProvider);
                      context.pushReplacement('/ai/interview/${j['id']}');
                    }
                  } catch (e) {
                    if (context.mounted) {
                      AppSnackbar.show(
                        context,
                        ApiException.from(e).message,
                        error: true,
                      );
                    }
                  }
                },
              ),
            ],
          ),
        ),
      ],
    );
    return ListView(
      padding: EdgeInsets.symmetric(
        horizontal: context.hPad,
        vertical: AppSpacing.md,
      ),
      children: [
        MaxWidth(
          maxWidth: 1100,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        children: [
                          score,
                          const SizedBox(height: AppSpacing.md),
                          topics,
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(child: lists),
                  ],
                )
              else ...[
                score,
                const SizedBox(height: AppSpacing.md),
                topics,
                const SizedBox(height: AppSpacing.md),
                lists,
              ],
              const SizedBox(height: AppSpacing.md),
              TextButton.icon(
                onPressed: () =>
                    setState(() => _showTranscript = !_showTranscript),
                icon: Icon(
                  _showTranscript
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                ),
                label: Text(
                  _showTranscript ? 'Hide transcript' : 'Show transcript',
                ),
              ),
              if (_showTranscript)
                for (final t in i.history) ...[
                  _QuestionBubble(text: t.question, followUp: t.followUp),
                  _AnswerBubble(turn: t),
                ],
              const SizedBox(height: AppSpacing.md),
              Text(
                r.disclaimer,
                style: AppTypography.caption,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.lg),
            ],
          ),
        ),
      ],
    );
  }
}

class _TopicTile extends StatelessWidget {
  const _TopicTile({required this.t});
  final TopicResult t;
  @override
  Widget build(BuildContext context) {
    final ratio = t.maxScore == 0 ? 0.0 : t.score / t.maxScore;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(t.label, style: AppTypography.bodyStrong)),
              Text(
                t.answered
                    ? '${t.score.toStringAsFixed(1)}/${t.maxScore}'
                    : 'Skipped',
                style: AppTypography.caption.copyWith(
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          AnimatedProgressIndicator(
            value: ratio,
            height: 6,
            color: _scoreColor(ratio),
          ),
          const SizedBox(height: 6),
          Text(t.feedback, style: AppTypography.secondary),
        ],
      ),
    );
  }
}

class _BulletCard extends StatelessWidget {
  const _BulletCard({
    required this.title,
    required this.icon,
    required this.color,
    required this.background,
    required this.items,
  });
  final String title;
  final IconData icon;
  final Color color, background;
  final List<String> items;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(AppSpacing.md + 4),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(AppRadius.card),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: AppTypography.cardTitle.copyWith(fontSize: 16),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final s in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 8, right: 10),
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Expanded(child: Text(s, style: AppTypography.body)),
              ],
            ),
          ),
      ],
    ),
  );
}

class _ApplyDialog extends StatefulWidget {
  const _ApplyDialog({required this.topics});
  final List<String> topics;
  @override
  State<_ApplyDialog> createState() => _ApplyDialogState();
}

class _ApplyDialogState extends State<_ApplyDialog> {
  late final Set<String> _selected = widget.topics.toSet();
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Apply answers to your profile'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'The selected fields on your startup profile will be replaced with your interview answers.',
            style: AppTypography.secondary,
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final t in widget.topics)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _selected.contains(t),
              title: Text(interviewProfileFields[t] ?? t),
              onChanged: (v) => setState(
                () => v == true ? _selected.add(t) : _selected.remove(t),
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: _selected.isEmpty
            ? null
            : () => Navigator.pop(context, _selected),
        child: const Text('Apply'),
      ),
    ],
  );
}
