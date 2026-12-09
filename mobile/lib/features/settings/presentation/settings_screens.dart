import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/authentication/session_controller.dart';
import '../../../core/config/app_config.dart';
import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/providers.dart';
import '../../../core/responsive/responsive.dart';
import '../../../core/utilities/format.dart';
import '../../../core/widgets/buttons.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/inputs.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../shared/models/models.dart';
import '../../ai_assessment/presentation/ai_dashboard_screen.dart';
import 'my_profile_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(accountProvider);
    Widget group(String title, List<Widget> children) => Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              title.toUpperCase(),
              style: AppTypography.caption.copyWith(
                letterSpacing: 1,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          AppCard(
            padding: EdgeInsets.zero,
            shadow: false,
            child: Column(children: children),
          ),
        ],
      ),
    );
    Widget tile(IconData i, String t, VoidCallback onTap, {String? sub}) =>
        ListTile(
          leading: Icon(i, color: AppColors.primary),
          title: Text(t, style: AppTypography.body),
          subtitle: sub == null
              ? null
              : Text(sub, style: AppTypography.caption),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: onTap,
        );

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: MaxWidth(
        child: ListView(
          padding: EdgeInsets.all(context.hPad),
          children: [
            group('Account', [
              tile(
                Icons.person_outline_rounded,
                'Account settings',
                () => context.push('/settings/account'),
                sub: a?.email,
              ),
              tile(
                Icons.password_rounded,
                a?.hasPassword == false ? 'Set password' : 'Change password',
                () => context.push('/settings/password'),
              ),
              tile(
                Icons.key_rounded,
                'Authentication methods',
                () => context.push('/settings/auth-methods'),
              ),
              tile(
                Icons.devices_rounded,
                'Active sessions',
                () => context.push('/settings/sessions'),
              ),
            ]),
            group('Preferences', [
              tile(
                Icons.notifications_none_rounded,
                'Notification preferences',
                () => context.push('/settings/notifications'),
              ),
              tile(
                Icons.shield_outlined,
                'Privacy & data visibility',
                () => context.push('/settings/privacy'),
              ),
              tile(
                Icons.block_rounded,
                'Blocked users',
                () => context.push('/settings/blocked'),
              ),
            ]),
            group('About', [
              tile(
                Icons.auto_awesome_outlined,
                'AI assessment information',
                () => MethodologySheet.show(context),
              ),
              tile(
                Icons.help_outline_rounded,
                'Help & support',
                () => context.push('/settings/help'),
              ),
              tile(
                Icons.description_outlined,
                'Terms of service',
                () => context.push('/legal/terms'),
              ),
              tile(
                Icons.privacy_tip_outlined,
                'Privacy policy',
                () => context.push('/legal/privacy'),
              ),
            ]),
            group('Danger zone', [
              ListTile(
                leading: const Icon(
                  Icons.logout_rounded,
                  color: AppColors.warning,
                ),
                title: const Text('Log out of all devices'),
                onTap: () async {
                  if (await AppDialog.confirm(
                    context,
                    title: 'Log out everywhere?',
                    message:
                        'All sessions, including this one, will be signed out.',
                    confirmLabel: 'Log out all',
                  )) {
                    await ref
                        .read(sessionProvider.notifier)
                        .logout(allDevices: true);
                  }
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.delete_forever_outlined,
                  color: AppColors.error,
                ),
                title: Text(
                  'Delete account',
                  style: AppTypography.body.copyWith(color: AppColors.error),
                ),
                onTap: () => context.push('/settings/delete'),
              ),
            ]),
            const LogoutButton(),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}

class AccountSettingsScreen extends ConsumerStatefulWidget {
  const AccountSettingsScreen({super.key});
  @override
  ConsumerState<AccountSettingsScreen> createState() =>
      _AccountSettingsScreenState();
}

class _AccountSettingsScreenState extends ConsumerState<AccountSettingsScreen> {
  late final _name = TextEditingController(
    text: ref.read(accountProvider)?.fullName,
  );
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = ref.watch(accountProvider)!;
    return Scaffold(
      appBar: AppBar(title: const Text('Account settings')),
      body: MaxWidth(
        child: ListView(
          padding: EdgeInsets.all(context.hPad),
          children: [
            AppTextField(label: 'Full name', controller: _name),
            const SizedBox(height: 16),
            InfoRow(
              icon: Icons.mail_outline_rounded,
              label: 'Email',
              value: a.email,
            ),
            InfoRow(
              icon: Icons.verified_user_outlined,
              label: 'Email verified',
              value: a.emailVerified ? 'Yes' : 'No',
            ),
            if (!a.emailVerified)
              TextButton(
                onPressed: () => context.push('/verify-email'),
                child: const Text('Verify email now'),
              ),
            InfoRow(
              icon: Icons.badge_outlined,
              label: 'Role',
              value: a.role?.label ?? '—',
            ),
            const SizedBox(height: 20),
            AppPrimaryButton(
              label: 'Save',
              loading: _saving,
              onPressed: () async {
                setState(() => _saving = true);
                try {
                  final r = await ref
                      .read(apiClientProvider)
                      .patch<Json>(
                        '/profiles/me',
                        data: {'fullName': _name.text.trim()},
                      );
                  ref
                      .read(sessionProvider.notifier)
                      .setAccount(Account.fromJson(r['account'] as Json));
                  if (context.mounted) {
                    AppSnackbar.show(context, 'Saved', success: true);
                  }
                } catch (e) {
                  if (context.mounted) AppSnackbar.error(context, e);
                } finally {
                  if (mounted) setState(() => _saving = false);
                }
              },
            ),
            const SizedBox(height: 12),
            AppSecondaryButton(
              label: 'Export my data',
              icon: Icons.download_rounded,
              onPressed: () async {
                // The export endpoint requires authentication, so fetch it and share the JSON.
                try {
                  final data = await ref
                      .read(apiClientProvider)
                      .get<dynamic>('/me/export');
                  if (!context.mounted) return;
                  await showDialog<void>(
                    context: context,
                    builder: (c) => AlertDialog(
                      title: const Text('Your data export'),
                      content: SizedBox(
                        width: 520,
                        height: 360,
                        child: SingleChildScrollView(
                          child: SelectableText(
                            const JsonEncoder.withIndent('  ').convert(data),
                            style: AppTypography.caption,
                          ),
                        ),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(c),
                          child: const Text('Close'),
                        ),
                      ],
                    ),
                  );
                } catch (e) {
                  if (context.mounted) AppSnackbar.error(context, e);
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}

class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});
  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController(),
      _new = TextEditingController(),
      _confirm = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    _confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasPw = ref.watch(accountProvider)?.hasPassword ?? true;
    return Scaffold(
      appBar: AppBar(title: Text(hasPw ? 'Change password' : 'Set password')),
      body: MaxWidth(
        child: Form(
          key: _form,
          child: ListView(
            padding: EdgeInsets.all(context.hPad),
            children: [
              if (hasPw) ...[
                AppPasswordField(
                  controller: _current,
                  label: 'Current password',
                  validator: (v) => Validators.required(v, 'Current password'),
                ),
                const SizedBox(height: 16),
              ],
              AppPasswordField(
                controller: _new,
                label: 'New password',
                newPassword: true,
                validator: Validators.password,
              ),
              const SizedBox(height: 16),
              AppPasswordField(
                controller: _confirm,
                label: 'Confirm new password',
                newPassword: true,
                validator: (v) =>
                    v != _new.text ? 'Passwords do not match' : null,
              ),
              const SizedBox(height: 8),
              Text(
                'Other devices will be signed out.',
                style: AppTypography.caption,
              ),
              const SizedBox(height: 20),
              AppPrimaryButton(
                label: 'Update password',
                loading: _saving,
                onPressed: () async {
                  if (!_form.currentState!.validate()) return;
                  setState(() => _saving = true);
                  try {
                    await ref
                        .read(apiClientProvider)
                        .post<dynamic>(
                          '/auth/change-password',
                          data: {
                            if (hasPw) 'currentPassword': _current.text,
                            'newPassword': _new.text,
                          },
                        );
                    await ref.read(sessionProvider.notifier).reloadAccount();
                    if (context.mounted) {
                      AppSnackbar.show(
                        context,
                        'Password updated',
                        success: true,
                      );
                      context.pop();
                    }
                  } catch (e) {
                    if (context.mounted) AppSnackbar.error(context, e);
                  } finally {
                    if (mounted) setState(() => _saving = false);
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final _providersStatusProvider = FutureProvider.autoDispose<Json>(
  (ref) => ref.watch(apiClientProvider).get<Json>('/auth/providers'),
);

class AuthMethodsScreen extends ConsumerWidget {
  const AuthMethodsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(_providersStatusProvider);
    final a = ref.watch(accountProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Authentication methods')),
      body: AsyncView<Json>(
        value: v,
        data: (p) => MaxWidth(
          child: ListView(
            padding: EdgeInsets.all(context.hPad),
            children: [
              _method(
                Icons.mail_outline_rounded,
                'Email & password',
                a?.hasPassword == true ? 'Enabled' : 'Not set',
                true,
              ),
              _method(
                Icons.g_mobiledata_rounded,
                'Google',
                p['google'] == true ? 'Available' : 'Not configured on server',
                p['google'] == true,
              ),
              _method(
                Icons.apple,
                'Apple',
                p['apple'] == true
                    ? 'Available on iOS'
                    : 'Not configured on server',
                p['apple'] == true,
              ),
              _method(
                Icons.sms_outlined,
                'Phone OTP',
                'Requires an SMS provider (not configured)',
                false,
              ),
              const SizedBox(height: 12),
              Text(
                'Email delivery: ${p['emailDelivery'] == 'smtp' ? 'SMTP configured' : 'development log only'}',
                style: AppTypography.caption,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _method(IconData i, String t, String s, bool ok) => ListTile(
    leading: Icon(i, color: AppColors.primary, size: 28),
    title: Text(t),
    subtitle: Text(s),
    trailing: Icon(
      ok ? Icons.check_circle_rounded : Icons.remove_circle_outline_rounded,
      color: ok ? AppColors.success : AppColors.textSecondary,
    ),
  );
}

final _sessionsProvider = FutureProvider.autoDispose<List<Json>>(
  (ref) async =>
      (await ref.watch(apiClientProvider).get<List<dynamic>>('/auth/sessions'))
          .cast<Json>(),
);

class SessionsScreen extends ConsumerWidget {
  const SessionsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(_sessionsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Active sessions')),
      body: AsyncView<List<Json>>(
        value: v,
        onRetry: () => ref.invalidate(_sessionsProvider),
        data: (list) => MaxWidth(
          child: ListView(
            padding: EdgeInsets.all(context.hPad),
            children: [
              for (final s in list)
                ListTile(
                  leading: Icon(
                    s['platform'] == 'web'
                        ? Icons.language_rounded
                        : Icons.smartphone_rounded,
                    color: AppColors.primary,
                  ),
                  title: Text(
                    '${s['platform'] ?? 'Unknown'}${s['current'] == true ? ' · this device' : ''}',
                  ),
                  subtitle: Text(
                    'Last active ${Fmt.dateTime(DateTime.parse(s['lastUsedAt'] as String).toLocal())}\n${s['userAgent'] ?? ''}',
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  isThreeLine: true,
                  trailing: s['current'] == true
                      ? null
                      : TextButton(
                          onPressed: () async {
                            await ref
                                .read(apiClientProvider)
                                .delete<dynamic>('/auth/sessions/${s['id']}');
                            ref.invalidate(_sessionsProvider);
                          },
                          child: const Text('Revoke'),
                        ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

final _prefsProvider = FutureProvider.autoDispose<Json>(
  (ref) => ref.watch(apiClientProvider).get<Json>('/notifications/preferences'),
);

class NotificationPrefsScreen extends ConsumerWidget {
  const NotificationPrefsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(_prefsProvider);
    Future<void> set(String k, bool val) async {
      try {
        await ref
            .read(apiClientProvider)
            .put<dynamic>('/notifications/preferences', data: {k: val});
        ref.invalidate(_prefsProvider);
      } catch (e) {
        if (context.mounted) AppSnackbar.error(context, e);
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: AsyncView<Json>(
        value: v,
        onRetry: () => ref.invalidate(_prefsProvider),
        data: (p) => MaxWidth(
          child: ListView(
            padding: EdgeInsets.all(context.hPad),
            children: [
              if (p['pushConfigured'] != true || !AppConfig.firebaseEnabled)
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: AppColors.warningSoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    'Push notifications are not configured for this environment. In-app notifications still work. See docs/DEPLOYMENT.md.',
                    style: AppTypography.caption.copyWith(
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              for (final e in {
                'matches': 'New matches & connection requests',
                'messages': 'Messages',
                'meetings': 'Meeting requests & reminders',
                'community': 'Likes, comments & followers',
                'assessments': 'AI assessment results',
              }.entries)
                SwitchListTile(
                  value: p[e.key] == true,
                  onChanged: (v) => set(e.key, v),
                  title: Text(e.value),
                ),
              const Divider(),
              SwitchListTile(
                value: p['hidePreviews'] == true,
                onChanged: (v) => set('hidePreviews', v),
                title: const Text('Hide content in lock-screen previews'),
                subtitle: const Text(
                  'Push notifications show a generic message instead of names or text',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class PrivacySettingsScreen extends ConsumerWidget {
  const PrivacySettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = ref.watch(accountProvider)!;
    Future<void> set(String k, bool v) async {
      try {
        final r = await ref
            .read(apiClientProvider)
            .patch<Json>('/profiles/me', data: {k: v});
        ref
            .read(sessionProvider.notifier)
            .setAccount(Account.fromJson(r['account'] as Json));
      } catch (e) {
        if (context.mounted) AppSnackbar.error(context, e);
      }
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Privacy')),
      body: MaxWidth(
        child: ListView(
          padding: EdgeInsets.all(context.hPad),
          children: [
            SwitchListTile(
              value: a.discoverable,
              onChanged: (v) => set('discoverable', v),
              title: const Text('Show me in discovery'),
              subtitle: const Text(
                'Turn off to pause appearing in other users’ decks',
              ),
            ),
            SwitchListTile(
              value: a.showOnlineStatus,
              onChanged: (v) => set('showOnlineStatus', v),
              title: const Text('Show online status'),
              subtitle: const Text('Matches can see when you are online'),
            ),
            SwitchListTile(
              value: a.showReadReceipts,
              onChanged: (v) => set('showReadReceipts', v),
              title: const Text('Send read receipts'),
            ),
            SwitchListTile(
              value: a.aiProcessingConsent,
              onChanged: (v) => set('aiProcessingConsent', v),
              title: const Text('Allow external AI processing'),
              subtitle: const Text(
                'Lets the pitch assistant send your startup data to the configured AI provider. Rubric assessments always run on our own servers.',
              ),
            ),
            if (a.role == UserRole.founder) ...[
              const Divider(height: 32),
              ListTile(
                leading: const Icon(
                  Icons.lock_outline_rounded,
                  color: AppColors.primary,
                ),
                title: const Text('Confidential data visibility'),
                subtitle: const Text(
                  'Choose who sees your financial metrics and pitch deck',
                ),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/setup/founder?edit=1'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

final _blockedProvider = FutureProvider.autoDispose<List<Json>>(
  (ref) async =>
      (await ref.watch(apiClientProvider).get<List<dynamic>>('/blocks'))
          .cast<Json>(),
);

class BlockedUsersScreen extends ConsumerWidget {
  const BlockedUsersScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(_blockedProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Blocked users')),
      body: AsyncView<List<Json>>(
        value: v,
        onRetry: () => ref.invalidate(_blockedProvider),
        data: (list) => list.isEmpty
            ? const AppEmptyState(
                icon: Icons.block_rounded,
                title: 'No blocked users',
                message: 'People you block will appear here.',
              )
            : ListView(
                padding: EdgeInsets.all(context.hPad),
                children: [
                  for (final u in list)
                    ListTile(
                      leading: AppAvatar(
                        name: u['fullName'] as String,
                        url: u['avatarUrl'] as String?,
                      ),
                      title: Text(u['fullName'] as String),
                      trailing: TextButton(
                        onPressed: () async {
                          await ref
                              .read(apiClientProvider)
                              .delete<dynamic>('/blocks/${u['id']}');
                          ref.invalidate(_blockedProvider);
                        },
                        child: const Text('Unblock'),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}

class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});
  @override
  ConsumerState<DeleteAccountScreen> createState() =>
      _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _pw = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _pw.dispose();
    _confirm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasPw = ref.watch(accountProvider)?.hasPassword ?? true;
    return Scaffold(
      appBar: AppBar(title: const Text('Delete account')),
      body: MaxWidth(
        child: ListView(
          padding: EdgeInsets.all(context.hPad),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.errorSoft,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text(
                'This permanently deletes your profile, startup, matches, messages, posts and AI history. This cannot be undone.',
                style: AppTypography.secondary.copyWith(color: AppColors.error),
              ),
            ),
            const SizedBox(height: 20),
            if (hasPw) ...[
              AppPasswordField(controller: _pw, label: 'Password'),
              const SizedBox(height: 16),
            ],
            AppTextField(
              label: 'Type DELETE to confirm',
              controller: _confirm,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 20),
            AppSecondaryButton(
              label: 'Delete my account',
              destructive: true,
              loading: _busy,
              onPressed: _confirm.text != 'DELETE'
                  ? null
                  : () async {
                      setState(() => _busy = true);
                      try {
                        await ref
                            .read(apiClientProvider)
                            .delete<dynamic>(
                              '/auth/account',
                              data: {
                                if (hasPw) 'password': _pw.text,
                                'confirm': 'DELETE',
                              },
                            );
                        await ref
                            .read(sessionProvider.notifier)
                            .accountDeleted();
                      } catch (e) {
                        if (context.mounted) AppSnackbar.error(context, e);
                      } finally {
                        if (mounted) setState(() => _busy = false);
                      }
                    },
            ),
          ],
        ),
      ),
    );
  }
}

class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});
  @override
  Widget build(BuildContext context) {
    const faqs = [
      (
        'How does matching work?',
        'When you and another member both tap Interested, a match is created and a private conversation opens.',
      ),
      (
        'What is the AI assessment?',
        'A transparent rubric scores your startup information across 7 categories. It is not a prediction of success.',
      ),
      (
        'Who can see my financials?',
        'You choose: everyone, matches only (default) or only you.',
      ),
      (
        'How do I report someone?',
        'Use the ••• menu on any profile, post or chat and choose Report.',
      ),
    ];
    return Scaffold(
      appBar: AppBar(title: const Text('Help & support')),
      body: MaxWidth(
        child: ListView(
          padding: EdgeInsets.all(context.hPad),
          children: [
            for (final f in faqs)
              ExpansionTile(
                title: Text(f.$1, style: AppTypography.bodyStrong),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Text(f.$2, style: AppTypography.secondary),
                  ),
                ],
              ),
            const SizedBox(height: 20),
            AppSecondaryButton(
              label: 'Email support',
              icon: Icons.mail_outline_rounded,
              onPressed: () => launchUrl(
                Uri.parse(
                  'mailto:support@foundermatch.example?subject=FounderMatch%20support',
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Version 1.0.0 · ${kReleaseMode ? 'release' : 'development'} build',
              style: AppTypography.caption,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
