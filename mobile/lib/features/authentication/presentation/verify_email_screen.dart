import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/authentication/session_controller.dart';
import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/providers.dart';
import '../../../core/widgets/buttons.dart';
import '../../../core/widgets/feedback.dart';
import 'auth_layout.dart';

/// Six-digit email verification code entry with autofocus, paste support and resend countdown.
class VerifyEmailScreen extends ConsumerStatefulWidget {
  const VerifyEmailScreen({super.key});
  @override
  ConsumerState<VerifyEmailScreen> createState() => _VerifyEmailScreenState();
}

class _VerifyEmailScreenState extends ConsumerState<VerifyEmailScreen> {
  final _code = TextEditingController();
  final _focus = FocusNode();
  Timer? _timer;
  int _seconds = 60;
  bool _loading = false;
  String? _error;
  String? _devCode;

  @override
  void initState() {
    super.initState();
    _devCode = ref.read(sessionProvider).devVerificationCode;
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    setState(() => _seconds = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (_seconds <= 1) t.cancel();
      if (mounted) setState(() => _seconds--);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _code.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    if (_code.text.length != 6) {
      return setState(() => _error = 'Enter the 6-digit code');
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final email = ref.read(accountProvider)!.email;
      await ref
          .read(apiClientProvider)
          .post<dynamic>(
            '/auth/verify-email',
            data: {'email': email, 'code': _code.text},
          );
      await ref.read(sessionProvider.notifier).reloadAccount();
      if (mounted) AppSnackbar.show(context, 'Email verified', success: true);
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _resend() async {
    try {
      final r = await ref
          .read(apiClientProvider)
          .post<Map<String, dynamic>>('/auth/resend-verification');
      setState(
        () => _devCode = (r['dev'] as Map?)?['verificationCode'] as String?,
      );
      _startTimer();
      if (mounted) AppSnackbar.show(context, 'A new code was sent');
    } catch (e) {
      if (mounted) AppSnackbar.error(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = ref.watch(accountProvider)?.email ?? '';
    return AuthLayout(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AuthHeader(
            title: 'Verify your email',
            subtitle: 'Enter the 6-digit code we sent to $email.',
          ),
          GestureDetector(
            onTap: () => _focus.requestFocus(),
            child: Stack(
              children: [
                // Invisible field captures typing, paste and SMS/email autofill.
                Opacity(
                  opacity: 0,
                  child: TextField(
                    controller: _code,
                    focusNode: _focus,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    autofillHints: const [AutofillHints.oneTimeCode],
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(6),
                    ],
                    onChanged: (v) {
                      setState(() => _error = null);
                      if (v.length == 6) _verify();
                    },
                  ),
                ),
                Semantics(
                  label:
                      'Verification code, ${_code.text.length} of 6 digits entered',
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate(6, (i) {
                      final filled = i < _code.text.length;
                      final active = i == _code.text.length && _focus.hasFocus;
                      return AnimatedContainer(
                        duration: AppDurations.fast,
                        width: 48,
                        height: 58,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: filled ? AppColors.lavender : Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: _error != null
                                ? AppColors.error
                                : (active
                                      ? AppColors.primary
                                      : AppColors.border),
                            width: active ? 2 : 1,
                          ),
                        ),
                        child: Text(
                          filled ? _code.text[i] : '',
                          style: AppTypography.section,
                        ),
                      );
                    }),
                  ),
                ),
              ],
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                _error!,
                style: AppTypography.secondary.copyWith(color: AppColors.error),
              ),
            ),
          if (_devCode != null)
            Container(
              margin: const EdgeInsets.only(top: 16),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.warningSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Development mode: email delivery is not configured on this server. Your code is $_devCode.',
                style: AppTypography.caption.copyWith(
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          const SizedBox(height: 24),
          AppPrimaryButton(
            label: 'Verify',
            onPressed: _verify,
            loading: _loading,
          ),
          const SizedBox(height: 12),
          Center(
            child: _seconds > 0
                ? Text(
                    'Resend code in 0:${_seconds.toString().padLeft(2, '0')}',
                    style: AppTypography.secondary,
                  )
                : TextButton(
                    onPressed: _resend,
                    child: const Text('Resend code'),
                  ),
          ),
          TextButton(
            onPressed: () =>
                ref.read(sessionProvider.notifier).deferVerification(),
            child: const Text('Verify later'),
          ),
          TextButton(
            onPressed: () => ref.read(sessionProvider.notifier).logout(),
            child: const Text('Use a different account'),
          ),
        ],
      ),
    );
  }
}
