import 'dart:math' as math;
import 'package:flutter/material.dart';

/// A validated, compact radial metric. Legacy class name is retained so all
/// earlier call sites share the same presentation; this is not a linear bar.
/// Invalid data never masquerades as a zero result.
class EduFlowValueBar extends StatelessWidget {
  const EduFlowValueBar(
      {super.key,
      required this.value,
      required this.total,
      required this.label,
      this.color,
      this.size = 64});
  final Object? value, total;
  final String label;
  final Color? color;
  final double size;

  static double? fraction(Object? value, Object? total) {
    final v = double.tryParse(value?.toString() ?? '');
    final t = double.tryParse(total?.toString() ?? '');
    if (v == null ||
        t == null ||
        !v.isFinite ||
        !t.isFinite ||
        t <= 0 ||
        v < 0 ||
        v > t) return null;
    return v / t;
  }

  @override
  Widget build(BuildContext context) {
    final ratio = fraction(value, total);
    if (ratio == null) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final percent = '${(ratio * 100).toStringAsFixed(0)}%';
    final ink = color ?? cs.primary;
    return Semantics(
      label: label,
      value: percent,
      child: ExcludeSemantics(
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          widthFactor: 1,
          heightFactor: 1,
          child: SizedBox.square(
            dimension: size,
            child: RepaintBoundary(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: ratio),
                duration:
                    reduced ? Duration.zero : const Duration(milliseconds: 650),
                curve: Curves.easeOutCubic,
                builder: (_, progress, __) => CustomPaint(
                  painter: _RadialTicks(progress, ink, cs.outlineVariant),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(percent,
                          style: TextStyle(
                              color: cs.onSurface,
                              fontWeight: FontWeight.w800,
                              fontSize: size * .21)),
                    ),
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

class _RadialTicks extends CustomPainter {
  final double fraction;
  final Color ink, track;
  _RadialTicks(this.fraction, this.ink, this.track);
  @override
  void paint(Canvas canvas, Size size) {
    const segments = 24;
    final center = size.center(Offset.zero);
    final radius = math.min(size.width, size.height) / 2 - 3;
    final rect = Rect.fromCircle(center: center, radius: radius);
    final step = math.pi * 2 / segments;
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.min(4, size.shortestSide / 16)
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < segments; i++) {
      final a = -math.pi / 2 + i * step;
      stroke.color = track;
      canvas.drawArc(rect, a, step * .58, false, stroke);
      final fill = (fraction * segments - i).clamp(0.0, 1.0);
      if (fill > 0) {
        stroke.color = ink;
        canvas.drawArc(rect, a, step * .58 * fill, false, stroke);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _RadialTicks old) =>
      old.fraction != fraction || old.ink != ink || old.track != track;
}

/// A compact two-dimensional dot matrix for confirmed scores. The dots are
/// proportional visual divisions, not literal exam counts.
class EduFlowDotMeter extends StatelessWidget {
  const EduFlowDotMeter(
      {super.key, required this.fraction, required this.label, this.color});
  final double fraction;
  final String label;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    if (!fraction.isFinite || fraction < 0 || fraction > 1)
      return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    return Semantics(
      label: label,
      value: '${(fraction * 100).toStringAsFixed(1)}%',
      child: ExcludeSemantics(
        child: Align(
          alignment: AlignmentDirectional.centerStart,
          child: RepaintBoundary(
              child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: fraction),
            duration:
                reduced ? Duration.zero : const Duration(milliseconds: 620),
            curve: Curves.easeOutCubic,
            builder: (_, p, __) => CustomPaint(
              key: const ValueKey('eduflow-dot-meter'),
              size: const Size(100, 30),
              painter: _DotMatrix(p, color ?? cs.primary, cs.outlineVariant),
            ),
          )),
        ),
      ),
    );
  }
}

class _DotMatrix extends CustomPainter {
  final double fraction;
  final Color ink, track;
  _DotMatrix(this.fraction, this.ink, this.track);
  @override
  void paint(Canvas canvas, Size size) {
    final brush = Paint();
    for (var i = 0; i < 12; i++) {
      final x = (i % 6 + .5) * size.width / 6;
      final y = (i ~/ 6 + .5) * size.height / 2;
      final fill = (fraction * 12 - i).clamp(0.0, 1.0).toDouble();
      brush.color = Color.lerp(track, ink, fill)!;
      canvas.drawCircle(
          Offset(x, y), math.min(size.width / 16, size.height / 5), brush);
    }
  }

  @override
  bool shouldRepaint(covariant _DotMatrix old) =>
      old.fraction != fraction || old.ink != ink || old.track != track;
}
