import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Lightweight controlled toggle: the ink responds immediately on pointer-down,
/// while a short spring-like thumb transition follows the actual model value.
/// A disabled or failed asynchronous action never leaves an optimistic switch
/// displaying the wrong underlying value. Layout remains fixed during motion.
class EduFlowSpringSwitchTile extends StatelessWidget {
  const EduFlowSpringSwitchTile({
    super.key,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    this.secondary,
    this.contentPadding = const EdgeInsets.symmetric(horizontal: 16),
    this.dense = false,
  });

  final Widget title;
  final Widget? subtitle;
  final Widget? secondary;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final EdgeInsetsGeometry contentPadding;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final enabled = onChanged != null;
    final reduceMotion = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    void toggle() => onChanged?.call(!value);
    return MergeSemantics(
      child: Semantics(
        toggled: value,
        enabled: enabled,
        onTap: enabled ? toggle : null,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            excludeFromSemantics: true,
            onTap: enabled ? toggle : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: contentPadding
                    .add(EdgeInsets.symmetric(vertical: dense ? 6 : 9)),
                child: Row(
                  children: [
                    if (secondary != null) ...[
                      secondary!,
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: DefaultTextStyle.merge(
                        style: TextStyle(
                            color:
                                enabled ? cs.onSurface : cs.onSurfaceVariant),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            title,
                            if (subtitle != null) ...[
                              const SizedBox(height: 4),
                              subtitle!,
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    RepaintBoundary(
                      child: SizedBox(
                        width: 54,
                        height: 32,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(end: value ? 1 : 0),
                          duration: reduceMotion
                              ? Duration.zero
                              : const Duration(milliseconds: 200),
                          curve: Curves.easeOutBack,
                          builder: (context, position, _) => CustomPaint(
                            painter: _SpringTogglePainter(
                              position: position,
                              enabled: enabled,
                              rtl: Directionality.of(context) ==
                                  TextDirection.rtl,
                              cs: cs,
                            ),
                          ),
                        ),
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

class _SpringTogglePainter extends CustomPainter {
  const _SpringTogglePainter(
      {required this.position,
      required this.enabled,
      required this.rtl,
      required this.cs});
  final double position;
  final bool enabled;
  final bool rtl;
  final ColorScheme cs;

  @override
  void paint(Canvas canvas, Size size) {
    final t = position.clamp(0.0, 1.0).toDouble();
    final x = rtl ? 1 - t : t;
    final rect = Offset.zero & size;
    final track =
        RRect.fromRectAndRadius(rect, Radius.circular(size.height / 2));
    final off = cs.surfaceContainerHighest;
    final fill = Color.lerp(off, cs.primary, t)!;
    final trackColor = enabled ? fill : Color.lerp(fill, cs.surface, .60)!;
    canvas.drawRRect(track, Paint()..color = trackColor);
    if (t < 1) {
      canvas.drawRRect(
          track.deflate(.75),
          Paint()
            ..color =
                cs.outline.withValues(alpha: (1 - t) * (enabled ? .8 : .35))
            ..strokeWidth = 1.5
            ..style = PaintingStyle.stroke);
    }
    // The thumb briefly elongates while traveling, then settles. No blur,
    // layout, image capture or per-frame page rebuild is required.
    final stretch = math.sin(math.pi * t) * 3.0;
    final center = Offset(16 + (size.width - 32) * x, size.height / 2);
    final thumb = Rect.fromCenter(
        center: center, width: 22 + stretch, height: 22 - stretch * .25);
    final ink = Color.lerp(cs.onSurfaceVariant, cs.onPrimary, t)!;
    canvas.drawRRect(RRect.fromRectAndRadius(thumb, const Radius.circular(12)),
        Paint()..color = enabled ? ink : ink.withValues(alpha: .4));
  }

  @override
  bool shouldRepaint(covariant _SpringTogglePainter oldDelegate) =>
      position != oldDelegate.position ||
      enabled != oldDelegate.enabled ||
      rtl != oldDelegate.rtl ||
      cs != oldDelegate.cs;
}
