import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/providers.dart';
import '../../../core/widgets/buttons.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/inputs.dart';
import 'auth_layout.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});
  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  bool _loading = false;
  bool _sent = false;
  String? _devToken;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      final r = await ref
          .read(apiClientProvider)
          .post<Map<String, dynamic>>(
            '/auth/forgot-password',
            data: {'email': _email.text.trim()},
          );
      setState(() {
        _sent = true;
        _devToken = (r['dev'] as Map?)?['resetToken'] as String?;
      });
    } catch (e) {
      if (mounted) AppSnackbar.error(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthLayout(
      showBack: true,
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AuthHeader(
              title: 'Reset your password',
              subtitle:
                  'Enter your registered email and we’ll send reset instructions.',
            ),
            if (!_sent) ...[
              AppTextField(
                label: 'Email',
                controller: _email,
                prefixIcon: Icons.mail_outline_rounded,
                keyboardType: TextInputType.emailAddress,
                validator: Validators.email,
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 24),
              AppPrimaryButton(
                label: 'Send Instructions',
                onPressed: _submit,
                loading: _loading,
              ),
            ] else ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.successSoft,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.mark_email_read_outlined,
                      color: AppColors.success,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'If an account exists for this email, reset instructions have been sent.',
                        style: AppTypography.secondary.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_devToken != null)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(
                    'Development mode: email delivery is not configured. Use the reset code shown on the next screen.',
                    style: AppTypography.caption.copyWith(
                      color: AppColors.warning,
                    ),
                  ),
                ),
              const SizedBox(height: 24),
              AppPrimaryButton(
                label: 'Enter Reset Code',
                onPressed: () => context.push(
                  '/reset-password${_devToken != null ? '?token=$_devToken' : ''}',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key, this.token});
  final String? token;
  @override
  ConsumerState<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _form = GlobalKey<FormState>();
  late final _token = TextEditingController(text: widget.token ?? '');
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _loading = false;
  bool _done = false;

  @override
  void dispose() {
    _token.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await ref
          .read(apiClientProvider)
          .post<dynamic>(
            '/auth/reset-password',
            data: {'token': _token.text.trim(), 'password': _password.text},
          );
      setState(() => _done = true);
    } catch (e) {
      if (mounted) AppSnackbar.error(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthLayout(
      showBack: true,
      child: _done
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  color: AppColors.success,
                  size: 72,
                ),
                const SizedBox(height: 16),
                Text(
                  'Password updated',
                  style: AppTypography.headingLarge,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  'All sessions were signed out for your security. Sign in with your new password.',
                  style: AppTypography.secondary,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                AppPrimaryButton(
                  label: 'Back to Sign In',
                  onPressed: () => context.go('/login'),
                ),
              ],
            )
          : Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const AuthHeader(
                    title: 'Choose a new password',
                    subtitle:
                        'Paste the reset code from your email and set a new password.',
                  ),
                  AppTextField(
                    label: 'Reset code',
                    controller: _token,
                    prefixIcon: Icons.key_rounded,
                    validator: (v) => Validators.required(v, 'Reset code'),
                  ),
                  const SizedBox(height: 16),
                  AppPasswordField(
                    controller: _password,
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
                        v != _password.text ? 'Passwords do not match' : null,
                  ),
                  const SizedBox(height: 24),
                  AppPrimaryButton(
                    label: 'Update Password',
                    onPressed: _submit,
                    loading: _loading,
                  ),
                ],
              ),
            ),
    );
  }
}

class LegalScreen extends StatelessWidget {
  const LegalScreen({super.key, required this.privacy});
  final bool privacy;

  @override
  Widget build(BuildContext context) {
    final sections = privacy
        ? const [
            (
              'What we collect',
              'Account details (name, email), profile and startup information you provide, messages, community content, and technical data needed to secure your sessions.',
            ),
            (
              'How we use it',
              'To run matchmaking, messaging, notifications and AI assessments. Rubric assessments run on our own servers. Your startup data is only sent to an external AI provider by the pitch assistant, and only after you enable AI processing consent.',
            ),
            (
              'Confidential data',
              'Financial metrics and pitch decks default to “Matches only”. You can change visibility at any time in your startup settings.',
            ),
            (
              'Your rights',
              'You can export your data and permanently delete your account from Settings.',
            ),
          ]
        : const [
            (
              'Using FounderMatch AI',
              'FounderMatch AI helps founders, investors and mentors connect. You must provide accurate information and respect other members.',
            ),
            (
              'No investment advice',
              'AI assessments and compatibility scores are heuristic decision aids. They are not investment, legal or financial advice and do not predict success. The platform does not transfer funds or complete investments.',
            ),
            (
              'Content',
              'You are responsible for the content you post. We may remove content or suspend accounts that violate these terms.',
            ),
            (
              'Portfolio project',
              'This application is a portfolio project. Demo profiles are fictional and clearly labelled.',
            ),
          ];
    return Scaffold(
      appBar: AppBar(
        title: Text(privacy ? 'Privacy Policy' : 'Terms of Service'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          for (final s in sections) ...[
            Text(s.$1, style: AppTypography.cardTitle),
            const SizedBox(height: 6),
            Text(
              s.$2,
              style: AppTypography.body.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 20),
          ],
        ],
      ),
    );
  }
}
