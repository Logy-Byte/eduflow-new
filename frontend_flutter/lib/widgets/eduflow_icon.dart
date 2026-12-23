import 'package:flutter/material.dart';
import 'eduflow_canvas_glyphs.dart';
import 'eduflow_icon_map.dart';

/// Reusable app icon with genuine offline Hugeicons Free rounded vectors.
/// Retains IconData identity for controls, semantics and existing route logic.
class EduFlowIcon extends Icon {
  const EduFlowIcon(super.icon,
      {super.key,
      super.size,
      super.color,
      super.fill,
      super.weight,
      super.grade,
      super.opticalSize,
      super.shadows,
      super.semanticLabel,
      super.textDirection,
      super.applyTextScaling,
      super.blendMode});

  @override
  Widget build(BuildContext context) {
    final name = eduFlowGlyphs[icon];
    if (name == null) return super.build(context);
    final theme = IconTheme.of(context);
    final nominal = size ?? theme.size ?? 24;
    final dimension = (applyTextScaling ?? theme.applyTextScaling ?? false)
        ? MediaQuery.textScalerOf(context).scale(nominal)
        : nominal;
    final ink =
        (color ?? theme.color ?? Theme.of(context).colorScheme.onSurface)
            .withValues(
                alpha: (color ??
                            theme.color ??
                            Theme.of(context).colorScheme.onSurface)
                        .a *
                    (theme.opacity ?? 1));
    return EduFlowGlyph(
        name: name,
        size: dimension,
        color: ink,
        semanticLabel: semanticLabel,
        matchTextDirection: icon?.matchTextDirection ?? false);
  }
}

class EduFlowGlyph extends StatelessWidget {
  const EduFlowGlyph(
      {super.key,
      required this.name,
      this.size = 24,
      this.color,
      this.semanticLabel,
      this.matchTextDirection = false});
  final String name;
  final double size;
  final Color? color;
  final String? semanticLabel;
  final bool matchTextDirection;
  @override
  Widget build(BuildContext context) {
    final ink = color ??
        IconTheme.of(context).color ??
        Theme.of(context).colorScheme.onSurface;
    // A parent like a 44px circular badge may impose tight constraints.
    // Center loosens those constraints before giving the vector its nominal
    // size, preventing the artwork from filling the entire badge/control.
    return Semantics(
        label: semanticLabel,
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: SizedBox.square(
            dimension: size,
            child: Transform.flip(
              flipX: matchTextDirection &&
                  Directionality.of(context) == TextDirection.rtl,
              child: CustomPaint(
                key: ValueKey('eduflow-vector-$name'),
                painter: EduFlowCanvasGlyphPainter(name, ink),
              ),
            ),
          ),
        ));
  }
}

/// Transparent, precompiled role + contact combinations. No raster artwork,
/// background, masking tile or overlapping independently-sized widgets.
class EduFlowContactGlyph extends StatelessWidget {
  const EduFlowContactGlyph(
      {super.key,
      this.parent = false,
      this.faculty = false,
      required this.email,
      this.color,
      this.size = 22});
  final bool parent, faculty, email;
  final Color? color;
  final double size;
  @override
  Widget build(BuildContext context) => EduFlowGlyph(
      name:
          '${faculty ? 'Faculty' : parent ? 'Parent' : 'Student'}${email ? 'Email' : 'Phone'}',
      size: size,
      color: color);
}

/// Back is deliberately a synchronous stroke chevron, never a platform-default
/// arrow or asynchronously decoded artwork. It occupies a full touch target.
class EduFlowBackButton extends StatelessWidget {
  const EduFlowBackButton({super.key, this.onPressed});
  final VoidCallback? onPressed;
  static Widget? maybe(BuildContext context) =>
      Navigator.of(context).canPop() ? const EduFlowBackButton() : null;
  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
        constraints: const BoxConstraints.tightFor(width: 48, height: 48),
        onPressed: onPressed ?? () => Navigator.of(context).maybePop(),
        icon: const EduFlowIcon(Icons.chevron_left_rounded, size: 24),
      );
}
