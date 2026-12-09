import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/authentication/session_controller.dart';
import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/providers.dart';
import '../../../core/widgets/buttons.dart';
import '../../../core/widgets/feedback.dart';
import '../../../shared/models/models.dart';

class RoleSelectionScreen extends ConsumerStatefulWidget {
  const RoleSelectionScreen({super.key});
  @override
  ConsumerState<RoleSelectionScreen> createState() =>
      _RoleSelectionScreenState();
}

class _RoleSelectionScreenState extends ConsumerState<RoleSelectionScreen> {
  late String? _role =
      ref.read(sessionProvider).preferredRole ??
      ref.read(accountProvider)?.role?.api;
  bool _loading = false;

  static const _options = [
    (
      'FOUNDER',
      'Startup Founder',
      'Find investors, build your network and grow your startup.',
      Icons.rocket_launch_rounded,
    ),
    (
      'INVESTOR',
      'Investor',
      'Discover promising startups and explore investment opportunities.',
      Icons.account_balance_rounded,
    ),
    (
      'MENTOR',
      'Mentor',
      'Connect with founders and support entrepreneurial growth.',
      Icons.school_rounded,
    ),
  ];

  Future<void> _continue() async {
    if (_role == null) return;
    setState(() => _loading = true);
    try {
      final r = await ref
          .read(apiClientProvider)
          .post<Json>('/profiles/me/role', data: {'role': _role});
      await ref.read(sessionProvider.notifier).refreshTokens();
      ref
          .read(sessionProvider.notifier)
          .setAccount(Account.fromJson(r['account'] as Json));
    } catch (e) {
      if (mounted) AppSnackbar.error(context, e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(24),
              children: [
                const SizedBox(height: 12),
                Text(
                  'How will you use\nFounderMatch AI?',
                  style: AppTypography.headingLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  'Choose your role. This shapes your profile, discovery and matches.',
                  style: AppTypography.secondary.copyWith(fontSize: 15),
                ),
                const SizedBox(height: 28),
                for (final o in _options) ...[
                  _RoleCard(
                    title: o.$2,
                    description: o.$3,
                    icon: o.$4,
                    selected: _role == o.$1,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _role = o.$1);
                    },
                  ),
                  const SizedBox(height: 14),
                ],
                const SizedBox(height: 16),
                AppPrimaryButton(
                  label: 'Continue',
                  onPressed: _role == null ? null : _continue,
                  loading: _loading,
                ),
                TextButton(
                  onPressed: () => ref.read(sessionProvider.notifier).logout(),
                  child: const Text('Sign out'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.selected,
    required this.onTap,
  });
  final String title;
  final String description;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      label: title,
      child: AnimatedScale(
        scale: selected ? 1.0 : 0.985,
        duration: AppDurations.fast,
        child: AnimatedContainer(
          duration: AppDurations.medium,
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: selected ? AppColors.lavender : Colors.white,
            borderRadius: BorderRadius.circular(AppRadius.card),
            border: Border.all(
              color: selected ? AppColors.primary : AppColors.border,
              width: selected ? 2 : 1,
            ),
            boxShadow: selected ? AppShadows.glow : AppShadows.soft,
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.card),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    AnimatedContainer(
                      duration: AppDurations.medium,
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        gradient: selected ? primaryGradient : null,
                        color: selected ? null : AppColors.lavender,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Icon(
                        icon,
                        color: selected ? Colors.white : AppColors.primary,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: AppTypography.cardTitle),
                          const SizedBox(height: 4),
                          Text(description, style: AppTypography.secondary),
                        ],
                      ),
                    ),
                    AnimatedSwitcher(
                      duration: AppDurations.fast,
                      transitionBuilder: (c, a) =>
                          ScaleTransition(scale: a, child: c),
                      child: selected
                          ? const Icon(
                              Icons.check_circle_rounded,
                              key: ValueKey(1),
                              color: AppColors.primary,
                              size: 28,
                            )
                          : const Icon(
                              Icons.circle_outlined,
                              key: ValueKey(0),
                              color: AppColors.border,
                              size: 28,
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
