import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Presentation only: callers trigger this after an authoritative mutation
/// succeeds; the widget never changes a record, delays its API, or simulates
/// a successful update. A stable record key retains the finite animation.
class RecordFeedbackMotion extends StatelessWidget {
  final Widget child;
  final int shineRevision;
  final bool removing;
  const RecordFeedbackMotion({
    super.key,
    required this.child,
    this.shineRevision = 0,
    this.removing = false,
  });

  static bool _reduced(BuildContext context) =>
      MediaQuery.disableAnimationsOf(context) ||
      MediaQuery.accessibleNavigationOf(context);

  static Duration removalDelay(BuildContext context) =>
      _reduced(context) ? Duration.zero : const Duration(milliseconds: 260);

  @override
  Widget build(BuildContext context) {
    final reduced = _reduced(context);
    final content = Stack(fit: StackFit.passthrough, children: [
      child,
      if (shineRevision > 0 && !removing && !reduced)
        Positioned.fill(
          child: IgnorePointer(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: TweenAnimationBuilder<double>(
                key: ValueKey(shineRevision),
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 420),
                curve: Curves.easeOutCubic,
                builder: (context, value, _) => CustomPaint(
                  painter: _SuccessShinePainter(
                      value, Theme.of(context).colorScheme.primary),
                ),
              ),
            ),
          ),
        ),
    ]);
    return IgnorePointer(
      ignoring: removing,
      child: ExcludeSemantics(
        excluding: removing,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: removing ? 1 : 0),
          duration: removalDelay(context),
          curve: Curves.easeInCubic,
          child: content,
          builder: (context, value, child) => Opacity(
            opacity: 1 - value,
            child: Transform.scale(scale: 1 - .045 * value, child: child),
          ),
        ),
      ),
    );
  }
}

class _SuccessShinePainter extends CustomPainter {
  final double progress;
  final Color primary;
  const _SuccessShinePainter(this.progress, this.primary);
  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1 || size.isEmpty) return;
    final x = -size.width * .4 + progress * size.width * 1.65;
    final a = math.sin(progress * math.pi) * .20;
    final r = Rect.fromLTWH(x - 35, 0, 85, size.height);
    canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              primary.withValues(alpha: 0),
              Colors.white.withValues(alpha: a),
              primary.withValues(alpha: 0)
            ],
          ).createShader(r));
  }

  @override
  bool shouldRepaint(covariant _SuccessShinePainter old) =>
      old.progress != progress || old.primary != primary;
}
