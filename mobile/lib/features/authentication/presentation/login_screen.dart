import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/authentication/session_controller.dart';
import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/providers.dart';
import '../../../core/widgets/buttons.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/inputs.dart';
import '../data/social_auth.dart';
import 'auth_layout.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});
  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  late bool _remember = ref.read(localCacheProvider).rememberSession;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (ref.read(sessionProvider).expired && mounted) {
        AppSnackbar.show(
          context,
          'Your session expired. Please sign in again.',
        );
      }
    });
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await ref
          .read(sessionProvider.notifier)
          .login(_email.text.trim(), _password.text, remember: _remember);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _google() async {
    if (!SocialAuth.googleAvailable) {
      return AppSnackbar.show(
        context,
        'Google Sign-In is not configured for this build. Use email sign-in, or see docs/AUTHENTICATION.md.',
      );
    }
    try {
      final token = await SocialAuth.googleIdToken();
      if (token != null) {
        await ref.read(sessionProvider.notifier).signInWithGoogle(token);
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, e);
    }
  }

  Future<void> _apple() async {
    if (!SocialAuth.appleAvailable) {
      return AppSnackbar.show(
        context,
        'Sign in with Apple is not configured for this build.',
      );
    }
    try {
      final c = await SocialAuth.appleCredential();
      if (c != null) {
        await ref.read(sessionProvider.notifier).signInWithApple(c.$1, c.$2);
      }
    } catch (e) {
      if (mounted) AppSnackbar.error(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthLayout(
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AuthHeader(
              title: 'Welcome Back',
              subtitle:
                  'Sign in to continue discovering your next opportunity.',
            ),
            AppTextField(
              label: 'Email',
              controller: _email,
              hint: 'you@company.com',
              prefixIcon: Icons.mail_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              validator: Validators.email,
            ),
            const SizedBox(height: 16),
            AppPasswordField(
              controller: _password,
              validator: (v) => Validators.required(v, 'Password'),
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Checkbox(
                  value: _remember,
                  onChanged: (v) => setState(() => _remember = v ?? true),
                  activeColor: AppColors.primary,
                ),
                Text('Remember me', style: AppTypography.secondary),
                const Spacer(),
                TextButton(
                  onPressed: () => context.push('/forgot-password'),
                  child: const Text('Forgot Password?'),
                ),
              ],
            ),
            if (_error != null)
              Container(
                margin: const EdgeInsets.only(top: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.errorSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline_rounded,
                      color: AppColors.error,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _error!,
                        style: AppTypography.secondary.copyWith(
                          color: AppColors.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 20),
            AppPrimaryButton(
              label: 'Sign In',
              onPressed: _submit,
              loading: _loading,
            ),
            const OrDivider(),
            AppSecondaryButton(
              label: 'Continue with Google',
              leading: const GoogleGlyph(),
              onPressed: _google,
            ),
            if (SocialAuth.appleSupportedPlatform) ...[
              const SizedBox(height: 12),
              AppSecondaryButton(
                label: 'Continue with Apple',
                icon: Icons.apple,
                onPressed: _apple,
              ),
            ],
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text("Don't have an account?", style: AppTypography.secondary),
                TextButton(
                  onPressed: () => context.go('/register'),
                  child: const Text('Sign Up'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
