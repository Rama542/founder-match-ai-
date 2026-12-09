import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../design_system/tokens.dart';
import '../design_system/typography.dart';

/// Original FounderMatch AI mark: two interlocking rounded links (founder + investor)
/// joined by a spark node (AI-powered connection). Drawn in code so it scales crisply.
class FounderMatchMark extends StatelessWidget {
  const FounderMatchMark({
    super.key,
    this.size = 56,
    this.progress = 1,
    this.onDark = false,
  });

  final double size;

  /// 0..1 — animates the connection stroke drawing in (used on the splash screen).
  final double progress;
  final bool onDark;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'FounderMatch AI logo',
    child: SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _MarkPainter(progress, onDark)),
    ),
  );
}

class _MarkPainter extends CustomPainter {
  _MarkPainter(this.progress, this.onDark);
  final double progress;
  final bool onDark;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width;
    final stroke = s * 0.075;
    final rect = Offset.zero & size;
    final shader = onDark
        ? const LinearGradient(
            colors: [Colors.white, Color(0xFFE9E4FF)],
          ).createShader(rect)
        : primaryGradient.createShader(rect);
    final p = Paint()
      ..shader = shader
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;

    // Left link (founder) and right link (investor): rounded rectangles rotated ±45°.
    void link(Offset c, double angle) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(angle);
      final r = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset.zero, width: s * 0.30, height: s * 0.56),
        Radius.circular(s * 0.15),
      );
      final path = Path()..addRRect(r);
      for (final m in path.computeMetrics()) {
        canvas.drawPath(m.extractPath(0, m.length * progress.clamp(0, 1)), p);
      }
      canvas.restore();
    }

    link(Offset(s * 0.36, s * 0.56), -math.pi / 4);
    link(Offset(s * 0.62, s * 0.44), -math.pi / 4);

    // Spark (AI) node at the top-right.
    if (progress > 0.6) {
      final o = ((progress - 0.6) / 0.4).clamp(0.0, 1.0);
      final c = Offset(s * 0.84, s * 0.16);
      final spark = Paint()
        ..color = (onDark ? Colors.white : AppColors.premium).withValues(
          alpha: o,
        );
      final path = Path();
      final r1 = s * 0.11 * o, r2 = s * 0.035 * o;
      for (var i = 0; i < 8; i++) {
        final r = i.isEven ? r1 : r2;
        final a = i * math.pi / 4 - math.pi / 2;
        final pt = c + Offset(math.cos(a) * r, math.sin(a) * r);
        i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
      }
      canvas.drawPath(path..close(), spark);
    }
  }

  @override
  bool shouldRepaint(covariant _MarkPainter old) =>
      old.progress != progress || old.onDark != onDark;
}

class FounderMatchWordmark extends StatelessWidget {
  const FounderMatchWordmark({
    super.key,
    this.size = 40,
    this.showTagline = false,
    this.center = false,
  });
  final double size;
  final bool showTagline;
  final bool center;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: center
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            FounderMatchMark(size: size),
            SizedBox(width: size * 0.25),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: 'FounderMatch',
                    style: AppTypography.cardTitle.copyWith(
                      fontSize: size * 0.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  TextSpan(
                    text: ' AI',
                    style: AppTypography.cardTitle.copyWith(
                      fontSize: size * 0.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (showTagline) ...[
          const SizedBox(height: 8),
          Text(
            'Great Ideas. Right Investors. Limitless Possibilities.',
            style: AppTypography.caption,
            textAlign: center ? TextAlign.center : TextAlign.start,
          ),
        ],
      ],
    );
  }
}
