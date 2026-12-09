import 'package:flutter/material.dart';

import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/responsive/responsive.dart';
import '../../../core/widgets/logo.dart';

/// Auth screens: single column on phones; split brand panel + form on tablets/desktop.
class AuthLayout extends StatelessWidget {
  const AuthLayout({super.key, required this.child, this.showBack = false});
  final Widget child;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final form = SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: AutofillGroup(child: child),
          ),
        ),
      ),
    );
    final appBar = showBack
        ? AppBar(backgroundColor: Colors.transparent)
        : null;
    if (context.isCompact) {
      return Scaffold(
        backgroundColor: Colors.white,
        appBar: appBar,
        body: form,
      );
    }
    return Scaffold(
      backgroundColor: Colors.white,
      body: Row(
        children: [
          Expanded(
            child: Container(
              decoration: const BoxDecoration(gradient: primaryGradient),
              padding: const EdgeInsets.all(48),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const FounderMatchMark(size: 44, onDark: true),
                      const SizedBox(width: 12),
                      Text(
                        'FounderMatch AI',
                        style: AppTypography.cardTitle.copyWith(
                          color: Colors.white,
                          fontSize: 22,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    'Great Ideas.\nRight Investors.\nLimitless Possibilities.',
                    style: AppTypography.display.copyWith(
                      color: Colors.white,
                      fontSize: 40,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'AI-powered matchmaking for founders, investors and mentors.',
                    style: AppTypography.body.copyWith(color: Colors.white70),
                  ),
                  const Spacer(),
                ],
              ),
            ),
          ),
          Expanded(
            child: Scaffold(
              backgroundColor: Colors.white,
              appBar: appBar,
              body: form,
            ),
          ),
        ],
      ),
    );
  }
}

class AuthHeader extends StatelessWidget {
  const AuthHeader({super.key, required this.title, required this.subtitle});
  final String title;
  final String subtitle;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (context.isCompact) ...[
        const FounderMatchMark(size: 52),
        const SizedBox(height: 24),
      ],
      Text(title, style: AppTypography.headingLarge),
      const SizedBox(height: 8),
      Text(subtitle, style: AppTypography.secondary.copyWith(fontSize: 15)),
      const SizedBox(height: 28),
    ],
  );
}

class OrDivider extends StatelessWidget {
  const OrDivider({super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 20),
    child: Row(
      children: [
        const Expanded(child: Divider()),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text('or continue with', style: AppTypography.caption),
        ),
        const Expanded(child: Divider()),
      ],
    ),
  );
}

class GoogleGlyph extends StatelessWidget {
  const GoogleGlyph({super.key});
  @override
  Widget build(BuildContext context) => Container(
    width: 22,
    height: 22,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(color: AppColors.border),
    ),
    child: Text(
      'G',
      style: AppTypography.caption.copyWith(
        color: const Color(0xFF4285F4),
        fontWeight: FontWeight.w800,
        fontSize: 13,
      ),
    ),
  );
}
