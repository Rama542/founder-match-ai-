import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../../../../core/design_system/tokens.dart';
import '../../../../core/design_system/typography.dart';

enum SwipeAction { interested, pass, details }

/// Lets action buttons drive the same animated swipe as a gesture.
class SwipeDeckController extends ChangeNotifier {
  _SwipeDeckState? _state;
  void swipe(SwipeAction a) => _state?._programmatic(a);
  bool get busy => _state?._busy ?? false;
}

/// Custom Tinder-style card stack built from raw gestures + AnimationController.
///
/// * Drag translates and rotates the top card proportionally to horizontal offset.
/// * Release beyond a distance threshold OR above a fling velocity completes the swipe.
/// * Otherwise the card returns to centre using a critically-damped spring simulation.
/// * The next card scales up as the top card moves away.
/// * Upward fling/drag opens the full profile instead of discarding the card.
class SwipeDeck<T> extends StatefulWidget {
  const SwipeDeck({
    super.key,
    required this.items,
    required this.itemBuilder,
    required this.onSwipe,
    required this.keyOf,
    this.controller,
    this.visibleCount = 3,
  });

  final List<T> items;
  final Widget Function(BuildContext context, T item, bool isTop) itemBuilder;

  /// Called after the fly-out animation for interested/pass, or on details (card returns to centre).
  final void Function(T item, SwipeAction action) onSwipe;
  final Object Function(T item) keyOf;
  final SwipeDeckController? controller;
  final int visibleCount;

  @override
  State<SwipeDeck<T>> createState() => _SwipeDeckState<T>();
}

class _SwipeDeckState<T> extends State<SwipeDeck<T>>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim = AnimationController.unbounded(
    vsync: this,
  );
  Offset _offset = Offset.zero;
  Offset _animFrom = Offset.zero;
  Offset _animTo = Offset.zero;
  bool _busy = false;
  bool _passedThreshold = false;
  Size _size = Size.zero;

  static const _flingVelocity = 900.0;
  double get _threshold => _size.width * 0.28;
  bool get _reduceMotion =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  @override
  void initState() {
    super.initState();
    widget.controller?._state = this;
    _anim.addListener(
      () => setState(
        () => _offset = Offset.lerp(_animFrom, _animTo, _anim.value)!,
      ),
    );
  }

  @override
  void didUpdateWidget(covariant SwipeDeck<T> old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller?._state = null;
      widget.controller?._state = this;
    }
  }

  @override
  void dispose() {
    if (widget.controller?._state == this) widget.controller?._state = null;
    _anim.dispose();
    super.dispose();
  }

  void _onPanUpdate(DragUpdateDetails d) {
    if (_busy) return;
    setState(() => _offset += d.delta);
    final crossed = _offset.dx.abs() > _threshold;
    if (crossed != _passedThreshold) {
      _passedThreshold = crossed;
      if (crossed) HapticFeedback.selectionClick();
    }
  }

  void _onPanEnd(DragEndDetails d) {
    if (_busy) return;
    final v = d.velocity.pixelsPerSecond;
    if (_offset.dx > _threshold || v.dx > _flingVelocity) {
      _flyOut(SwipeAction.interested, v);
      return;
    }
    if (_offset.dx < -_threshold || v.dx < -_flingVelocity) {
      _flyOut(SwipeAction.pass, v);
      return;
    }
    if ((_offset.dy < -_threshold && _offset.dx.abs() < _threshold) ||
        v.dy < -_flingVelocity) {
      _springBack(v);
      HapticFeedback.lightImpact();
      widget.onSwipe(widget.items.first, SwipeAction.details);
      return;
    }
    _springBack(v);
  }

  /// Return-to-centre using a spring simulation seeded with the release velocity.
  void _springBack([Offset velocity = Offset.zero]) {
    _passedThreshold = false;
    _animFrom = _offset;
    _animTo = Offset.zero;
    if (_reduceMotion) {
      setState(() => _offset = Offset.zero);
      return;
    }
    final distance = _offset.distance == 0 ? 1.0 : _offset.distance;
    final normalizedVelocity =
        -(velocity.dx * _offset.dx + velocity.dy * _offset.dy) /
        (distance * distance);
    const spring = SpringDescription(mass: 1, stiffness: 420, damping: 28);
    _anim.value = 0;
    _anim.animateWith(
      SpringSimulation(spring, 0, 1, normalizedVelocity.clamp(-20.0, 20.0)),
    );
  }

  Future<void> _flyOut(
    SwipeAction action, [
    Offset velocity = Offset.zero,
  ]) async {
    if (widget.items.isEmpty) return;
    _busy = true;
    HapticFeedback.mediumImpact();
    final dir = action == SwipeAction.interested ? 1.0 : -1.0;
    _animFrom = _offset;
    _animTo = Offset(dir * _size.width * 1.6, _offset.dy + velocity.dy * 0.12);
    _anim.value = 0;
    if (!_reduceMotion) {
      await _anim.animateTo(
        1,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
    final item = widget.items.first;
    // Remove the card (parent state) and reset the offset in the same frame to avoid a flicker.
    widget.onSwipe(item, action);
    if (!mounted) return;
    _anim.stop();
    _animFrom = _animTo = Offset.zero;
    setState(() {
      _offset = Offset.zero;
      _passedThreshold = false;
    });
    _busy = false;
  }

  void _programmatic(SwipeAction a) {
    if (_busy || widget.items.isEmpty) return;
    if (a == SwipeAction.details) return widget.onSwipe(widget.items.first, a);
    _flyOut(a);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _size = constraints.biggest;
        final progress = _size.width == 0
            ? 0.0
            : (_offset.dx.abs() / _threshold).clamp(0.0, 1.0);
        final visible = widget.items.take(widget.visibleCount).toList();
        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                _programmatic(SwipeAction.interested),
            const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                _programmatic(SwipeAction.pass),
            const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                _programmatic(SwipeAction.details),
          },
          child: Focus(
            autofocus: true,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                for (var i = visible.length - 1; i >= 0; i--)
                  _buildCard(visible[i], i, progress),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCard(T item, int depth, double progress) {
    final card = RepaintBoundary(
      child: widget.itemBuilder(context, item, depth == 0),
    );
    if (depth > 0) {
      // Background cards: softly visible, scale up as the top card leaves.
      final eff = depth - (depth == 1 ? progress : 0.0);
      final scale = 1 - 0.05 * eff;
      return Positioned.fill(
        key: ValueKey(widget.keyOf(item)),
        child: IgnorePointer(
          child: Transform.translate(
            offset: Offset(0, 14.0 * eff),
            child: Transform.scale(
              scale: scale,
              alignment: Alignment.bottomCenter,
              child: Opacity(
                opacity: (1 - 0.25 * eff).clamp(0.0, 1.0),
                child: card,
              ),
            ),
          ),
        ),
      );
    }
    final angle =
        (_offset.dx / (_size.width == 0 ? 1 : _size.width)) * (math.pi / 9);
    final interestedOpacity = (_offset.dx / _threshold).clamp(0.0, 1.0);
    final passOpacity = (-_offset.dx / _threshold).clamp(0.0, 1.0);
    return Positioned.fill(
      key: ValueKey(widget.keyOf(item)),
      child: GestureDetector(
        onPanUpdate: _onPanUpdate,
        onPanEnd: _onPanEnd,
        child: Transform.translate(
          offset: _offset,
          child: Transform.rotate(
            angle: angle,
            alignment: const Alignment(0, 1.4),
            child: Stack(
              fit: StackFit.expand,
              children: [
                card,
                _Stamp(
                  label: 'INTERESTED',
                  color: AppColors.success,
                  opacity: interestedOpacity,
                  left: true,
                ),
                _Stamp(
                  label: 'PASS',
                  color: AppColors.error,
                  opacity: passOpacity,
                  left: false,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Stamp extends StatelessWidget {
  const _Stamp({
    required this.label,
    required this.color,
    required this.opacity,
    required this.left,
  });
  final String label;
  final Color color;
  final double opacity;
  final bool left;

  @override
  Widget build(BuildContext context) {
    if (opacity == 0) return const SizedBox.shrink();
    return IgnorePointer(
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.profileCard),
          color: color.withValues(alpha: 0.12 * opacity),
        ),
        child: Align(
          alignment: left
              ? const Alignment(-0.75, -0.8)
              : const Alignment(0.75, -0.8),
          child: Opacity(
            opacity: opacity,
            child: Transform.rotate(
              angle: left ? -0.25 : 0.25,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.9),
                  border: Border.all(color: color, width: 3),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  label,
                  style: AppTypography.section.copyWith(
                    color: color,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 2,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
