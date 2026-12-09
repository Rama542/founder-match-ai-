import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/design_system/tokens.dart';
import '../../../core/design_system/typography.dart';
import '../../../core/widgets/surfaces.dart';
import '../../../shared/models/models.dart';

/// Full-screen professional match celebration (purple gradient, connection line, subtle confetti).
class MatchCelebrationOverlay extends StatefulWidget {
  const MatchCelebrationOverlay({
    super.key,
    required this.me,
    required this.match,
    required this.onMessage,
    required this.onContinue,
  });

  final Account me;
  final Json match;
  final VoidCallback onMessage;
  final VoidCallback onContinue;

  static Future<void> show(
    BuildContext context, {
    required Account me,
    required Json match,
    required VoidCallback onMessage,
  }) {
    HapticFeedback.heavyImpact();
    return Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder(
        opaque: false,
        barrierDismissible: false,
        transitionDuration: const Duration(milliseconds: 400),
        pageBuilder: (c, a, _) => FadeTransition(
          opacity: a,
          child: MatchCelebrationOverlay(
            me: me,
            match: match,
            onMessage: () {
              Navigator.of(c).pop();
              onMessage();
            },
            onContinue: () => Navigator.of(c).pop(),
          ),
        ),
      ),
    );
  }

  @override
  State<MatchCelebrationOverlay> createState() =>
      _MatchCelebrationOverlayState();
}

class _MatchCelebrationOverlayState extends State<MatchCelebrationOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _confetti;

  @override
  void initState() {
    super.initState();
    _confetti = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..forward();
  }

  @override
  void dispose() {
    _confetti.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final other = (widget.match['otherUser'] as Json?) ?? const {};
    final compat = widget.match['compatibility'] as int?;
    final reasons = ((widget.match['reasons'] as List?) ?? const [])
        .cast<String>();
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF5038D8), Color(0xFF6955F5), Color(0xFF9277FF)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Stack(
          children: [
            if (!reduce)
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _confetti,
                    builder: (_, _) =>
                        CustomPaint(painter: _ConfettiPainter(_confetti.value)),
                  ),
                ),
              ),
            SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.handshake_rounded,
                                color: Colors.white,
                                size: 16,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'New connection',
                                style: AppTypography.caption.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ).animate().fadeIn().scale(
                          begin: const Offset(0.6, 0.6),
                          curve: Curves.elasticOut,
                          duration: 800.ms,
                        ),
                        const SizedBox(height: 28),
                        SizedBox(
                          height: 140,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _glowAvatar(
                                    widget.me.fullName,
                                    widget.me.avatarUrl,
                                  )
                                  .animate()
                                  .slideX(
                                    begin: -0.6,
                                    duration: 600.ms,
                                    curve: Curves.easeOutBack,
                                  )
                                  .fadeIn(),
                              Container(
                                    width: 44,
                                    height: 3,
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(2),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.white.withValues(
                                            alpha: 0.8,
                                          ),
                                          blurRadius: 12,
                                        ),
                                      ],
                                    ),
                                  )
                                  .animate(delay: 500.ms)
                                  .scaleX(
                                    duration: 500.ms,
                                    curve: Curves.easeOut,
                                  ),
                              _glowAvatar(
                                    other['fullName'] as String? ?? '',
                                    other['avatarUrl'] as String?,
                                  )
                                  .animate()
                                  .slideX(
                                    begin: 0.6,
                                    duration: 600.ms,
                                    curve: Curves.easeOutBack,
                                  )
                                  .fadeIn(),
                            ],
                          ),
                        ),
                        const SizedBox(height: 28),
                        Text(
                          "It's a Match!",
                          style: AppTypography.display.copyWith(
                            color: Colors.white,
                          ),
                        ).animate(delay: 300.ms).fadeIn().moveY(begin: 12),
                        const SizedBox(height: 10),
                        Text(
                          'Your visions align. Start a meaningful conversation.',
                          style: AppTypography.body.copyWith(
                            color: Colors.white70,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'You and ${other['fullName'] ?? 'your match'} are now connected.',
                          style: AppTypography.secondary.copyWith(
                            color: Colors.white70,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        if (compat != null) ...[
                          const SizedBox(height: 20),
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: Colors.white24),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.auto_awesome_rounded,
                                      color: Colors.white,
                                      size: 18,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '$compat% compatibility',
                                      style: AppTypography.bodyStrong.copyWith(
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                                for (final r in reasons.take(3))
                                  Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Icon(
                                          Icons.check_rounded,
                                          color: Colors.white70,
                                          size: 16,
                                        ),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(
                                            r,
                                            style: AppTypography.secondary
                                                .copyWith(color: Colors.white),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                              ],
                            ),
                          ).animate(delay: 600.ms).fadeIn(),
                        ],
                        const SizedBox(height: 32),
                        SizedBox(
                          width: double.infinity,
                          height: 56,
                          child: FilledButton.icon(
                            onPressed: widget.onMessage,
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: AppColors.primary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              textStyle: AppTypography.button,
                            ),
                            icon: const Icon(Icons.chat_bubble_rounded),
                            label: const Text('Send a Message'),
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          height: 56,
                          child: OutlinedButton(
                            onPressed: widget.onContinue,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Colors.white54),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              textStyle: AppTypography.button,
                            ),
                            child: const Text('Continue Discovering'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _glowAvatar(String name, String? url) => Container(
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      boxShadow: [
        BoxShadow(
          color: Colors.white.withValues(alpha: 0.45),
          blurRadius: 30,
          spreadRadius: 2,
        ),
      ],
    ),
    child: Container(
      padding: const EdgeInsets.all(4),
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
      ),
      child: AppAvatar(name: name, url: url, size: 112),
    ),
  );
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.t);
  final double t;
  static final _rng = math.Random(7);
  static final _pieces = List.generate(
    42,
    (_) => (
      _rng.nextDouble(),
      _rng.nextDouble(),
      _rng.nextDouble(),
      _rng.nextInt(3),
    ),
  );
  static const _colors = [Colors.white, AppColors.premium, Color(0xFFD9D1FF)];

  @override
  void paint(Canvas canvas, Size size) {
    for (final p in _pieces) {
      final y = (p.$2 * -0.3 + t * (0.8 + p.$3 * 0.6)) * size.height;
      final x = p.$1 * size.width + math.sin((t * 6) + p.$3 * 10) * 18;
      final paint = Paint()
        ..color = _colors[p.$4].withValues(alpha: (1 - t).clamp(0.0, 0.85));
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(t * 8 * p.$3);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-4, -2, 8, 4),
          const Radius.circular(1),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter old) => old.t != t;
}
