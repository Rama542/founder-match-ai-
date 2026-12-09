import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design_system/tokens.dart';
import '../design_system/typography.dart';

/// Animated circular score ring (0..max) with gradient stroke.
class AIScoreRing extends StatelessWidget {
  const AIScoreRing({
    super.key,
    required this.score,
    this.max = 100,
    this.size = 160,
    this.stroke = 14,
    this.caption,
    this.onDark = false,
  });

  final int? score;
  final int max;
  final double size;
  final double stroke;
  final String? caption;
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final target = score == null ? 0.0 : (score! / max).clamp(0.0, 1.0);
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Semantics(
      label: score == null ? 'Score unavailable' : 'Score $score out of $max',
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: target),
        duration: reduce ? Duration.zero : const Duration(milliseconds: 1200),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => SizedBox.square(
          dimension: size,
          child: CustomPaint(
            painter: _RingPainter(v, stroke, onDark),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: score == null ? '—' : '${(v * max).round()}',
                          style: AppTypography.display.copyWith(
                            fontSize: size * 0.24,
                            color: onDark
                                ? Colors.white
                                : AppColors.textPrimary,
                          ),
                        ),
                        TextSpan(
                          text: '/$max',
                          style: AppTypography.secondary.copyWith(
                            fontSize: size * 0.09,
                            color: onDark
                                ? Colors.white70
                                : AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (caption != null)
                    Text(
                      caption!,
                      style: AppTypography.caption.copyWith(
                        color: onDark
                            ? Colors.white70
                            : AppColors.textSecondary,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.value, this.stroke, this.onDark);
  final double value;
  final double stroke;
  final bool onDark;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(
      stroke / 2,
      stroke / 2,
      size.width - stroke,
      size.height - stroke,
    );
    final track = Paint()
      ..color = onDark ? Colors.white24 : AppColors.lavender
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(rect, 0, math.pi * 2, false, track);
    if (value <= 0) return;
    final arc = Paint()
      ..shader = SweepGradient(
        startAngle: -math.pi / 2,
        endAngle: math.pi * 1.5,
        colors: onDark
            ? const [Colors.white, Color(0xFFE0D9FF)]
            : const [AppColors.primary, Color(0xFF9277FF), AppColors.primary],
        transform: const GradientRotation(-math.pi / 2),
      ).createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = stroke;
    canvas.drawArc(rect, -math.pi / 2, math.pi * 2 * value, false, arc);
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.value != value;
}

class StarRating extends StatelessWidget {
  const StarRating({
    super.key,
    required this.stars,
    this.size = 20,
    this.onDark = false,
  });
  final int stars;
  final double size;
  final bool onDark;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '$stars out of 5 stars',
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(
        5,
        (i) => Icon(
          i < stars ? Icons.star_rounded : Icons.star_outline_rounded,
          size: size,
          color: i < stars
              ? AppColors.premium
              : (onDark ? Colors.white38 : AppColors.border),
        ),
      ),
    ),
  );
}

/// Animated horizontal progress bar for category scores / profile completion.
class AnimatedProgressIndicator extends StatelessWidget {
  const AnimatedProgressIndicator({
    super.key,
    required this.value,
    this.height = 8,
    this.color,
  });
  final double value;
  final double height;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    return Semantics(
      value: '${(value * 100).round()}%',
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.clamp(0, 1)),
        duration: reduce ? Duration.zero : const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => ClipRRect(
          borderRadius: BorderRadius.circular(height),
          child: Stack(
            children: [
              Container(height: height, color: AppColors.lavender),
              FractionallySizedBox(
                widthFactor: v,
                child: Container(
                  height: height,
                  decoration: BoxDecoration(
                    gradient: color == null ? primaryGradient : null,
                    color: color,
                    borderRadius: BorderRadius.circular(height),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
