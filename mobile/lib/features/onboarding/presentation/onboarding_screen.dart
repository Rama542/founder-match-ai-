import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/authentication/session_controller.dart';
import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/widgets/ai_widgets.dart';
import '../../../core/widgets/buttons.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _page = PageController();
  int _index = 0;

  static const _pages = [
    (
      'Find Your Perfect Investor',
      'Your Next Big Opportunity Starts Here.',
      'Discover investors who believe in your vision and align with your startup journey.',
    ),
    (
      'Smarter Decisions with AI',
      'Discover Potential Beyond the Pitch.',
      'Understand startup strengths, identify opportunities and discover relevant investment matches with AI-powered insights.',
    ),
    (
      'Match. Connect. Grow.',
      'Build Meaningful Connections.',
      'Meet investors, start conversations and turn ambitious ideas into meaningful professional relationships.',
    ),
  ];

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await ref.read(sessionProvider.notifier).markOnboardingSeen();
    if (mounted) context.go('/register');
  }

  @override
  Widget build(BuildContext context) {
    final last = _index == _pages.length - 1;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 12, 0),
                    child: TextButton(
                      onPressed: _finish,
                      child: const Text('Skip'),
                    ),
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _page,
                    itemCount: _pages.length,
                    onPageChanged: (i) => setState(() => _index = i),
                    itemBuilder: (context, i) {
                      final p = _pages[i];
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          children: [
                            Expanded(
                              child: Center(child: _Illustration(index: i)),
                            ),
                            Text(
                              p.$1.toUpperCase(),
                              style: AppTypography.caption.copyWith(
                                color: AppColors.primary,
                                letterSpacing: 1.2,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              p.$2,
                              style: AppTypography.headingLarge,
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              p.$3,
                              style: AppTypography.secondary.copyWith(
                                fontSize: 15,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 32),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(
                    _pages.length,
                    (i) => AnimatedContainer(
                      duration: AppDurations.medium,
                      curve: Curves.easeOutCubic,
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: i == _index ? 28 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: i == _index
                            ? AppColors.primary
                            : AppColors.lavender,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
                  child: AppPrimaryButton(
                    label: last ? 'Get Started' : 'Next',
                    icon: last
                        ? Icons.rocket_launch_rounded
                        : Icons.arrow_forward_rounded,
                    onPressed: () => last
                        ? _finish()
                        : _page.nextPage(
                            duration: AppDurations.slow,
                            curve: Curves.easeOutCubic,
                          ),
                  ),
                ),
                TextButton(
                  onPressed: () async {
                    await ref
                        .read(sessionProvider.notifier)
                        .markOnboardingSeen();
                    if (context.mounted) context.go('/login');
                  },
                  child: const Text('I already have an account'),
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Purely decorative onboarding art built from real UI components (no stock imagery).
class _Illustration extends StatelessWidget {
  const _Illustration({required this.index});
  final int index;

  Widget _miniCard(String name, String sub, IconData icon) => Container(
    width: 150,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(24),
      boxShadow: AppShadows.card,
      border: Border.all(color: AppColors.border),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 44,
          height: 44,
          decoration: const BoxDecoration(
            gradient: primaryGradient,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: Colors.white),
        ),
        const SizedBox(height: 10),
        Text(name, style: AppTypography.bodyStrong.copyWith(fontSize: 14)),
        Text(sub, style: AppTypography.caption),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final bg = Container(
      width: 280,
      height: 280,
      decoration: const BoxDecoration(
        color: AppColors.lavender,
        shape: BoxShape.circle,
      ),
    );
    switch (index) {
      case 0:
        return Stack(
          alignment: Alignment.center,
          children: [
            bg,
            Positioned(
                  left: 10,
                  top: 60,
                  child: Transform.rotate(
                    angle: -0.12,
                    child: _miniCard(
                      'Founder',
                      'AgriTech · Seed',
                      Icons.rocket_launch_outlined,
                    ),
                  ),
                )
                .animate()
                .slideX(
                  begin: -0.3,
                  duration: 600.ms,
                  curve: Curves.easeOutCubic,
                )
                .fadeIn(),
            Positioned(
                  right: 10,
                  bottom: 50,
                  child: Transform.rotate(
                    angle: 0.1,
                    child: _miniCard(
                      'Investor',
                      'Seed · Series A',
                      Icons.account_balance_outlined,
                    ),
                  ),
                )
                .animate()
                .slideX(
                  begin: 0.3,
                  duration: 600.ms,
                  curve: Curves.easeOutCubic,
                )
                .fadeIn(),
            Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    boxShadow: AppShadows.glow,
                  ),
                  child: const Icon(
                    Icons.favorite_rounded,
                    color: AppColors.primary,
                    size: 28,
                  ),
                )
                .animate(delay: 500.ms)
                .scale(duration: 400.ms, curve: Curves.elasticOut),
          ],
        );
      case 1:
        return Stack(
          alignment: Alignment.center,
          children: [
            bg,
            const AIScoreRing(score: 81, size: 170, caption: 'Example score'),
            Positioned(
              top: 30,
              right: 0,
              child: _pill(Icons.trending_up_rounded, 'Traction +14%'),
            ).animate().fadeIn(delay: 400.ms).moveY(begin: 10),
            Positioned(
              bottom: 30,
              left: 0,
              child: _pill(Icons.auto_awesome_rounded, '94% Compatibility'),
            ).animate().fadeIn(delay: 700.ms).moveY(begin: 10),
          ],
        );
      default:
        return Stack(
          alignment: Alignment.center,
          children: [
            bg,
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _avatar(Icons.person_outline_rounded),
                Container(
                  width: 50,
                  height: 3,
                  decoration: const BoxDecoration(gradient: primaryGradient),
                ).animate().scaleX(duration: 600.ms),
                _avatar(Icons.business_center_outlined),
              ],
            ),
            Positioned(
              top: 50,
              left: 20,
              child: _bubble('Loved your pitch!'),
            ).animate().fadeIn(delay: 300.ms).moveY(begin: 8),
            Positioned(
              bottom: 50,
              right: 20,
              child: _bubble('Coffee next week?', mine: true),
            ).animate().fadeIn(delay: 700.ms).moveY(begin: 8),
          ],
        );
    }
  }

  Widget _pill(IconData i, String t) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(20),
      boxShadow: AppShadows.card,
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(i, size: 16, color: AppColors.primary),
        const SizedBox(width: 6),
        Text(
          t,
          style: AppTypography.caption.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );

  Widget _avatar(IconData i) => Container(
    width: 84,
    height: 84,
    decoration: BoxDecoration(
      gradient: primaryGradient,
      shape: BoxShape.circle,
      border: Border.all(color: Colors.white, width: 4),
      boxShadow: AppShadows.glow,
    ),
    child: Icon(i, color: Colors.white, size: 36),
  );

  Widget _bubble(String t, {bool mine = false}) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: mine ? AppColors.primary : Colors.white,
      borderRadius: BorderRadius.circular(18),
      boxShadow: AppShadows.card,
    ),
    child: Text(
      t,
      style: AppTypography.caption.copyWith(
        color: mine ? Colors.white : AppColors.textPrimary,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}
