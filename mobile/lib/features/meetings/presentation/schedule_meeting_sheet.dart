import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/design_system/typography.dart';
import '../../../core/providers.dart';
import '../../../core/utilities/format.dart';
import '../../../core/widgets/buttons.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/inputs.dart';
import 'meetings_screen.dart';

/// Request (or reschedule) a meeting. Times are picked in local time and sent as UTC
/// together with the user's IANA-style time zone name for display on both sides.
class ScheduleMeetingSheet extends ConsumerStatefulWidget {
  const ScheduleMeetingSheet({
    super.key,
    this.inviteeId,
    this.inviteeName,
    this.rescheduleId,
  });
  final String? inviteeId;
  final String? inviteeName;
  final String? rescheduleId;

  static Future<void> show(
    BuildContext context, {
    String? inviteeId,
    String? inviteeName,
    String? rescheduleId,
  }) => AppBottomSheet.show(
    context,
    builder: (_) => ScheduleMeetingSheet(
      inviteeId: inviteeId,
      inviteeName: inviteeName,
      rescheduleId: rescheduleId,
    ),
  );

  @override
  ConsumerState<ScheduleMeetingSheet> createState() =>
      _ScheduleMeetingSheetState();
}

class _ScheduleMeetingSheetState extends ConsumerState<ScheduleMeetingSheet> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController(text: 'Introductory meeting');
  final _agenda = TextEditingController();
  final _link = TextEditingController();
  DateTime _when = DateTime.now()
      .add(const Duration(days: 1))
      .copyWith(hour: 11, minute: 0, second: 0, millisecond: 0, microsecond: 0);
  int _duration = 30;
  bool _saving = false;

  @override
  void dispose() {
    _title.dispose();
    _agenda.dispose();
    _link.dispose();
    super.dispose();
  }

  String get _tz {
    final name = DateTime.now().timeZoneName;
    // Backend validates IANA names; fall back to UTC when the platform returns an abbreviation.
    return name.contains('/') ? name : 'UTC';
  }

  Future<void> _pick() async {
    final d = await showDatePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 180)),
      initialDate: _when,
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_when),
    );
    if (t == null) return;
    setState(() => _when = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    final api = ref.read(apiClientProvider);
    try {
      final body = {
        'startsAt': _when.toUtc().toIso8601String(),
        'durationMinutes': _duration,
        'timezone': _tz,
        if (_link.text.trim().isNotEmpty) 'meetingLink': _link.text.trim(),
        if (_agenda.text.trim().isNotEmpty) 'agenda': _agenda.text.trim(),
        'title': _title.text.trim(),
      };
      if (widget.rescheduleId != null) {
        await api.patch<dynamic>(
          '/meetings/${widget.rescheduleId}',
          data: body,
        );
      } else {
        await api.post<dynamic>(
          '/meetings',
          data: {...body, 'inviteeId': widget.inviteeId},
        );
      }
      ref.invalidate(meetingsProvider);
      if (mounted) {
        Navigator.pop(context);
        AppSnackbar.show(
          context,
          widget.rescheduleId != null
              ? 'New time proposed'
              : 'Meeting request sent',
          success: true,
        );
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, e);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        0,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Form(
        key: _form,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.rescheduleId != null
                    ? 'Propose a new time'
                    : 'Meet ${widget.inviteeName ?? ''}',
                style: AppTypography.section,
              ),
              const SizedBox(height: 16),
              AppTextField(
                label: 'Title',
                controller: _title,
                validator: (v) =>
                    (v ?? '').trim().length < 3 ? 'Enter a title' : null,
              ),
              const SizedBox(height: 14),
              AppSecondaryButton(
                label: Fmt.dateTime(_when),
                icon: Icons.event_rounded,
                onPressed: _pick,
              ),
              const SizedBox(height: 6),
              Text(
                'Your time zone: ${DateTime.now().timeZoneName}',
                style: AppTypography.caption,
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                children: [
                  for (final d in [15, 30, 45, 60])
                    ChoiceChip(
                      label: Text('$d min'),
                      selected: _duration == d,
                      onSelected: (_) => setState(() => _duration = d),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              AppTextField(label: 'Agenda', controller: _agenda, maxLines: 3),
              const SizedBox(height: 14),
              AppTextField(
                label: 'Meeting link (optional)',
                controller: _link,
                hint: 'https://meet.google.com/… or https://zoom.us/…',
                helper:
                    'Paste a link you created. FounderMatch does not generate video links.',
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return null;
                  return v.trim().startsWith('https://')
                      ? Validators.url(v)
                      : 'Links must start with https://';
                },
              ),
              const SizedBox(height: 20),
              AppPrimaryButton(
                label: widget.rescheduleId != null
                    ? 'Propose time'
                    : 'Send request',
                onPressed: _submit,
                loading: _saving,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
