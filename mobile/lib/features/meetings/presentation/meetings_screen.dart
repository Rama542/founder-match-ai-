import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/app_config.dart';
import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/providers.dart';
import '../../../core/responsive/responsive.dart';
import '../../../core/utilities/format.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../shared/models/models.dart';
import 'schedule_meeting_sheet.dart';

final meetingsProvider = FutureProvider.autoDispose
    .family<List<Meeting>, String>((ref, scope) async {
      final list = await ref
          .watch(apiClientProvider)
          .get<List<dynamic>>('/meetings', query: {'scope': scope});
      return list.map((e) => Meeting(e as Json)).toList();
    });

class MeetingsScreen extends ConsumerWidget {
  const MeetingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Meetings'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Upcoming'),
              Tab(text: 'Requests'),
              Tab(text: 'Past'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _MeetingList(scope: 'upcoming'),
            _MeetingList(scope: 'pending'),
            _MeetingList(scope: 'past'),
          ],
        ),
      ),
    );
  }
}

class _MeetingList extends ConsumerWidget {
  const _MeetingList({required this.scope});
  final String scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(meetingsProvider(scope));
    return RefreshIndicator(
      onRefresh: () => ref.refresh(meetingsProvider(scope).future),
      child: AsyncView<List<Meeting>>(
        value: v,
        onRetry: () => ref.invalidate(meetingsProvider(scope)),
        data: (list) => list.isEmpty
            ? ListView(
                children: [
                  SizedBox(
                    height: 420,
                    child: AppEmptyState(
                      icon: Icons.event_available_outlined,
                      title: scope == 'pending'
                          ? 'No pending requests'
                          : scope == 'past'
                          ? 'No past meetings'
                          : 'No upcoming meetings',
                      message:
                          'Schedule an introductory meeting from a match’s profile or chat.',
                    ),
                  ),
                ],
              )
            : MaxWidth(
                child: ListView.separated(
                  padding: EdgeInsets.all(context.hPad),
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (_, i) => _MeetingCard(meeting: list[i]),
                ),
              ),
      ),
    );
  }
}

class _MeetingCard extends ConsumerWidget {
  const _MeetingCard({required this.meeting});
  final Meeting meeting;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = meeting;
    Future<void> act(String action) async {
      try {
        await ref
            .read(apiClientProvider)
            .post<dynamic>('/meetings/${m.id}/$action');
        ref.invalidate(meetingsProvider);
      } catch (e) {
        if (context.mounted) AppSnackbar.error(context, e);
      }
    }

    final color = switch (m.status) {
      'ACCEPTED' => AppColors.success,
      'PENDING' => AppColors.warning,
      _ => AppColors.textSecondary,
    };
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 56,
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.lavender,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    Text(
                      Fmt.date(m.startsAt).split(' ')[1].toUpperCase(),
                      style: AppTypography.caption.copyWith(
                        color: AppColors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${m.startsAt.day}',
                      style: AppTypography.section.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(m.title, style: AppTypography.bodyStrong),
                    Text(
                      '${Fmt.dateTime(m.startsAt)} · ${m.durationMinutes} min',
                      style: AppTypography.caption,
                    ),
                    Text(
                      'with ${m.otherUser.fullName}',
                      style: AppTypography.caption.copyWith(
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              AppBadge(
                label: m.status[0] + m.status.substring(1).toLowerCase(),
                color: color,
                dense: true,
              ),
            ],
          ),
          if (m.agenda != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(m.agenda!, style: AppTypography.secondary),
            ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (m.status == 'PENDING' && !m.isOrganizer) ...[
                FilledButton(
                  onPressed: () => act('accept'),
                  child: const Text('Accept'),
                ),
                OutlinedButton(
                  onPressed: () => act('decline'),
                  child: const Text('Decline'),
                ),
              ],
              if (m.status == 'PENDING' || m.status == 'ACCEPTED') ...[
                OutlinedButton(
                  onPressed: () =>
                      ScheduleMeetingSheet.show(context, rescheduleId: m.id),
                  child: const Text('Reschedule'),
                ),
                TextButton(
                  onPressed: () => act('cancel'),
                  style: TextButton.styleFrom(foregroundColor: AppColors.error),
                  child: const Text('Cancel'),
                ),
              ],
              if (m.meetingLink != null)
                TextButton.icon(
                  onPressed: () => launchUrl(Uri.parse(m.meetingLink!)),
                  icon: const Icon(Icons.videocam_outlined),
                  label: const Text('Join'),
                ),
              if (m.status == 'ACCEPTED')
                TextButton.icon(
                  icon: const Icon(Icons.calendar_month_outlined),
                  label: const Text('Add to calendar'),
                  onPressed: () => _addToCalendar(context, m),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// Opens a Google Calendar template link (works on every platform without OAuth).
  /// A standards-based .ics export is also available from the API at /meetings/:id/ics.
  Future<void> _addToCalendar(BuildContext context, Meeting m) async {
    String f(DateTime d) =>
        '${d.toUtc().toIso8601String().replaceAll(RegExp(r'[-:]'), '').split('.').first}Z';
    final end = m.startsAt.add(Duration(minutes: m.durationMinutes));
    final uri = Uri.https('calendar.google.com', '/calendar/render', {
      'action': 'TEMPLATE',
      'text': m.title,
      'dates': '${f(m.startsAt)}/${f(end)}',
      'details':
          '${m.agenda ?? ''}\nFounderMatch AI meeting with ${m.otherUser.fullName}',
      if (m.meetingLink != null) 'location': m.meetingLink!,
    });
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
        context.mounted) {
      AppSnackbar.show(
        context,
        'Download the calendar file from ${AppConfig.apiBaseUrl}/meetings/${m.id}/ics',
      );
    }
  }
}
