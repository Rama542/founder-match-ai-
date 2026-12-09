import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/authentication/session_controller.dart';
import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/widgets/buttons.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/inputs.dart';
import 'auth_layout.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});
  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  String _role = 'FOUNDER';
  bool _terms = false;
  bool _loading = false;
  int _strength = 0;

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (!_terms) {
      return AppSnackbar.show(
        context,
        'Please accept the Terms of Service and Privacy Policy',
        error: true,
      );
    }
    setState(() => _loading = true);
    try {
      await ref
          .read(sessionProvider.notifier)
          .register(
            fullName: _name.text.trim(),
            email: _email.text.trim(),
            password: _password.text,
            role: _role,
          );
    } catch (e) {
      if (mounted) AppSnackbar.error(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const labels = ['Too weak', 'Weak', 'Fair', 'Good', 'Strong'];
    const colors = [
      AppColors.error,
      AppColors.error,
      AppColors.warning,
      AppColors.success,
      AppColors.success,
    ];
    return AuthLayout(
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AuthHeader(
              title: 'Create your account',
              subtitle: 'Join founders and investors building what’s next.',
            ),
            AppTextField(
              label: 'Full name',
              controller: _name,
              prefixIcon: Icons.person_outline_rounded,
              autofillHints: const [AutofillHints.name],
              validator: (v) => (v == null || v.trim().length < 2)
                  ? 'Enter your full name'
                  : null,
            ),
            const SizedBox(height: 16),
            AppTextField(
              label: 'Email',
              controller: _email,
              prefixIcon: Icons.mail_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              validator: Validators.email,
            ),
            const SizedBox(height: 16),
            AppPasswordField(
              controller: _password,
              newPassword: true,
              validator: Validators.password,
              onChanged: (v) =>
                  setState(() => _strength = Validators.strength(v)),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                for (var i = 0; i < 4; i++)
                  Expanded(
                    child: AnimatedContainer(
                      duration: AppDurations.fast,
                      height: 5,
                      margin: EdgeInsets.only(right: i < 3 ? 6 : 0),
                      decoration: BoxDecoration(
                        color: i < _strength
                            ? colors[_strength]
                            : AppColors.lavender,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  ),
                const SizedBox(width: 10),
                Text(
                  _password.text.isEmpty ? '' : labels[_strength],
                  style: AppTypography.caption.copyWith(
                    color: colors[_strength],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            AppPasswordField(
              controller: _confirm,
              label: 'Confirm password',
              newPassword: true,
              validator: (v) =>
                  v != _password.text ? 'Passwords do not match' : null,
            ),
            const SizedBox(height: 20),
            Text(
              'I am joining as',
              style: AppTypography.caption.copyWith(
                color: AppColors.textPrimary,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'FOUNDER',
                  label: Text('Founder'),
                  icon: Icon(Icons.rocket_launch_outlined),
                ),
                ButtonSegment(
                  value: 'INVESTOR',
                  label: Text('Investor'),
                  icon: Icon(Icons.account_balance_outlined),
                ),
                ButtonSegment(
                  value: 'MENTOR',
                  label: Text('Mentor'),
                  icon: Icon(Icons.school_outlined),
                ),
              ],
              selected: {_role},
              onSelectionChanged: (s) => setState(() => _role = s.first),
              style: SegmentedButton.styleFrom(
                selectedBackgroundColor: AppColors.lavender,
                selectedForegroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.border),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  value: _terms,
                  onChanged: (v) => setState(() => _terms = v ?? false),
                  activeColor: AppColors.primary,
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text.rich(
                      TextSpan(
                        style: AppTypography.secondary,
                        children: [
                          const TextSpan(text: 'I agree to the '),
                          TextSpan(
                            text: 'Terms of Service',
                            style: const TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                            recognizer: TapGestureRecognizer()
                              ..onTap = () => context.push('/legal/terms'),
                          ),
                          const TextSpan(text: ' and '),
                          TextSpan(
                            text: 'Privacy Policy',
                            style: const TextStyle(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                            recognizer: TapGestureRecognizer()
                              ..onTap = () => context.push('/legal/privacy'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            AppPrimaryButton(
              label: 'Create Account',
              onPressed: _submit,
              loading: _loading,
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Already have an account?',
                  style: AppTypography.secondary,
                ),
                TextButton(
                  onPressed: () => context.go('/login'),
                  child: const Text('Sign In'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
