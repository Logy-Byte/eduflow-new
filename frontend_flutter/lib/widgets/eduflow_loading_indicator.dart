import 'dart:math' as math;
import 'package:flutter/material.dart';

/// A brand-native, expressive indeterminate loading cue. It represents real
/// work only; callers retain their existing request state and error handling.
class EduFlowLoadingIndicator extends StatefulWidget {
  const EduFlowLoadingIndicator(
      {super.key, this.size = 36, this.label = 'Loading'});
  final double size;
  final String label;
  @override
  State<EduFlowLoadingIndicator> createState() =>
      _EduFlowLoadingIndicatorState();
}

class _EduFlowLoadingIndicatorState extends State<EduFlowLoadingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 2200));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context) ||
        !TickerMode.of(context);
    if (reduced) {
      _motion.stop();
      _motion.value = 0;
    } else if (!_motion.isAnimating) {
      _motion.repeat();
    }
  }

  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      label: widget.label,
      liveRegion: true,
      child: RepaintBoundary(
        child: SizedBox.square(
            dimension: widget.size,
            child: CustomPaint(
                painter: _FlowGlyph(_motion, cs.primary, cs.primaryContainer))),
      ),
    );
  }
}

class _FlowGlyph extends CustomPainter {
  _FlowGlyph(this.motion, this.color, this.background) : super(repaint: motion);
  final Animation<double> motion;
  final Color color, background;
  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    canvas.drawCircle(center, radius, Paint()..color = background);
    final t = motion.value * math.pi * 2;
    final amplitude = .06 + .15 * (.5 - .5 * math.cos(t));
    final points = List.generate(48, (i) {
      final a = i * 2 * math.pi / 48;
      final r = radius * .65 * (1 + amplitude * math.cos(4 * a + t));
      return center + Offset(math.cos(a + t / 2), math.sin(a + t / 2)) * r;
    });
    final path = Path()..addPolygon(points, true);
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _FlowGlyph oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.background != background ||
      oldDelegate.motion != motion;
}
