import 'package:eduflow_app/core/responsive_layout.dart';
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
                painter: switch (name) {
                  'AttendanceCorrection' => _AttendanceCorrectionPainter(ink),
                  'ArchiveBox' => _ArchiveBoxPainter(ink),
                  'BellRotation' => _BellRotationPainter(ink),
                  'InstitutionScope' ||
                  'DnsStatus' ||
                  'HostGlobe' ||
                  'PlanStatus' ||
                  'PaymentStatus' ||
                  'RegionMap' ||
                  'BoundaryWall' ||
                  'WaterDrop' ||
                  'AccessibleFacility' =>
                    _FieldCombinationPainter(name, ink),
                  _ => EduFlowCanvasGlyphPainter(name, ink),
                },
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

  /// Only a real pushed route has a visible back affordance. Local history
  /// entries for shell destinations implement system Back without changing
  /// root-screen chrome.
  static Widget? maybe(BuildContext context) =>
      ModalRoute.of(context)?.isFirst == false && Navigator.of(context).canPop()
          ? const EduFlowBackButton()
          : null;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      // AppBar.leading is typically 56dp wide. The surrounding cell may
      // expand, but the button's visible edge and overlay stay truly round.
      child: SizedBox.square(
        dimension: 48,
        child: Material(
          color: scheme.surfaceContainerLow,
          shape: CircleBorder(side: BorderSide(color: scheme.outlineVariant)),
          child: IconButton(
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            constraints: const BoxConstraints.tightFor(width: 48, height: 48),
            padding: EdgeInsets.zero,
            style: IconButton.styleFrom(shape: const CircleBorder()),
            onPressed: onPressed ?? () => Navigator.of(context).maybePop(),
            icon: const EduFlowIcon(Icons.chevron_left_rounded, size: 24),
          ),
        ),
      ),
    );
  }
}

/// Shared desktop record action treatment; mobile keeps its native touch
/// density. Color-coded icons keep their own semantic ink (for example delete).
ButtonStyle? eduFlowDetailActionStyle(BuildContext context) {
  if (!EduFlowResponsive.usesCenteredModal(MediaQuery.sizeOf(context).width))
    return null;
  final cs = Theme.of(context).colorScheme;
  return IconButton.styleFrom(
    backgroundColor: cs.surfaceContainerLow,
    overlayColor: cs.onSurface.withValues(alpha: .08),
    shape: CircleBorder(side: BorderSide(color: cs.outlineVariant)),
    fixedSize: const Size.square(40),
    minimumSize: const Size.square(40),
    padding: EdgeInsets.zero,
    tapTargetSize: MaterialTapTargetSize.padded,
  );
}

/// Original compound attendance checklist + pencil glyph. A distinct symbol
/// for corrections, with the checklist relation still visually apparent.
class _AttendanceCorrectionPainter extends CustomPainter {
  const _AttendanceCorrectionPainter(this.ink);
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final k = size.shortestSide / 24;
    canvas.save();
    canvas.translate((size.width - 24 * k) / 2, (size.height - 24 * k) / 2);
    canvas.scale(k);
    final p = Paint()
      ..color = ink
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    final checklist = Path()
      ..moveTo(3, 5.5)
      ..lineTo(5, 7.5)
      ..lineTo(8, 3.9)
      ..moveTo(11, 6)
      ..lineTo(21, 6)
      ..moveTo(3, 12.5)
      ..lineTo(5, 14.5)
      ..lineTo(8, 10.9)
      ..moveTo(11, 12.6)
      ..lineTo(16, 12.6)
      ..moveTo(3, 19)
      ..lineTo(9, 19);
    canvas.drawPath(checklist, p);
    // Pencil is drawn as part of the same outline, not a tiny overlapping icon.
    final pencil = Path()
      ..moveTo(12, 22)
      ..lineTo(13.3, 16.8)
      ..lineTo(19.4, 10.7)
      ..quadraticBezierTo(20.1, 10, 20.9, 10.8)
      ..lineTo(22.2, 12.1)
      ..quadraticBezierTo(23, 13, 22.2, 13.8)
      ..lineTo(16.1, 20)
      ..close()
      ..moveTo(18, 12.2)
      ..lineTo(21, 15.1);
    canvas.drawPath(pencil, p);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AttendanceCorrectionPainter oldDelegate) =>
      oldDelegate.ink != ink;
}

/// A labeled storage box rather than a zipped file or destructive trash icon.
class _ArchiveBoxPainter extends CustomPainter {
  const _ArchiveBoxPainter(this.ink);
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 24;
    if (scale <= 0) return;
    canvas.save();
    canvas.translate(
        (size.width - 24 * scale) / 2, (size.height - 24 * scale) / 2);
    canvas.scale(scale);
    final p = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.65
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(3, 4, 18, 5), const Radius.circular(1.5)),
        p);
    canvas.drawPath(
        Path()
          ..moveTo(5, 9)
          ..lineTo(5, 19)
          ..quadraticBezierTo(5, 20, 6.5, 20)
          ..lineTo(17.5, 20)
          ..quadraticBezierTo(19, 20, 19, 19)
          ..lineTo(19, 9),
        p);
    canvas.drawLine(const Offset(10, 13), const Offset(14, 13), p);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _ArchiveBoxPainter oldDelegate) =>
      oldDelegate.ink != ink;
}

/// School bell encircled by two directional arcs: a single transparent,
/// theme-aware outline distinct from the notification and timetable glyphs.
class _BellRotationPainter extends CustomPainter {
  const _BellRotationPainter(this.ink);
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final scale = size.shortestSide / 24;
    canvas.save();
    canvas.translate(
        (size.width - 24 * scale) / 2, (size.height - 24 * scale) / 2);
    canvas.scale(scale);
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..color = ink
      ..strokeWidth = 1.55
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    // Center bell and clapper, with both arrows drawn around its outline.
    final bell = Path()
      ..moveTo(12, 4.8)
      ..lineTo(12, 6.4)
      ..moveTo(12, 6.4)
      ..cubicTo(9.6, 6.4, 7.8, 8.4, 7.8, 10.8)
      ..lineTo(7.8, 13.1)
      ..quadraticBezierTo(7.8, 14.7, 6.4, 16.0)
      ..lineTo(17.6, 16.0)
      ..quadraticBezierTo(16.2, 14.7, 16.2, 13.1)
      ..lineTo(16.2, 10.8)
      ..cubicTo(16.2, 8.4, 14.4, 6.4, 12, 6.4)
      ..close()
      ..moveTo(10.4, 18.4)
      ..quadraticBezierTo(12, 20.4, 13.6, 18.4);
    canvas.drawPath(bell, p);

    final leftArc = Path()
      ..moveTo(8.0, 2.6)
      ..cubicTo(3.0, 4.1, 1.3, 9.3, 3.2, 13.2)
      ..moveTo(1.8, 10.9)
      ..lineTo(3.2, 13.2)
      ..lineTo(5.2, 11.3);
    final rightArc = Path()
      ..moveTo(16.0, 21.4)
      ..cubicTo(21.0, 19.9, 22.7, 14.7, 20.8, 10.8)
      ..moveTo(22.2, 13.1)
      ..lineTo(20.8, 10.8)
      ..lineTo(18.8, 12.7);
    canvas.drawPath(leftArc, p);
    canvas.drawPath(rightArc, p);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BellRotationPainter oldDelegate) =>
      oldDelegate.ink != ink;
}

/// Small synchronous stroke glyphs: category plus a distinct semantic badge.
class _FieldCombinationPainter extends CustomPainter {
  const _FieldCombinationPainter(this.name, this.ink);
  final String name;
  final Color ink;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final k = size.shortestSide / 24;
    canvas.save();
    canvas.translate((size.width - 24 * k) / 2, (size.height - 24 * k) / 2);
    canvas.scale(k);
    final p = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    void glyph(String n, double x, double y, double d) {
      canvas.save();
      canvas.translate(x, y);
      EduFlowCanvasGlyphPainter(n, ink).paint(canvas, Size.square(d));
      canvas.restore();
    }

    void line(double x, double y, double xx, double yy) =>
        canvas.drawLine(Offset(x, y), Offset(xx, yy), p);
    void check(double x, double y) {
      canvas.drawCircle(Offset(x, y), 4.0, p);
      canvas.drawPath(
          Path()
            ..moveTo(x - 1.8, y)
            ..lineTo(x - .4, y + 1.5)
            ..lineTo(x + 2, y - 1.5),
          p);
    }

    switch (name) {
      case 'InstitutionScope':
        glyph('Building03', .2, 1, 16);
        glyph('ShieldCheck', 12, 11, 12);
        break;
      case 'DnsStatus':
        glyph('ServerStack01', .2, .8, 17);
        check(18.5, 18.5);
        break;
      case 'HostGlobe':
        glyph('Globe02', .2, .4, 17);
        glyph('ServerStack01', 12, 12, 12);
        break;
      case 'PlanStatus':
      case 'PaymentStatus':
        glyph('CreditCard', 0, 1, 17);
        if (name == 'PlanStatus') {
          check(18.5, 18.5);
        } else {
          canvas.drawCircle(const Offset(18.5, 18.5), 4.3, p);
          line(18.5, 15.4, 18.5, 21.6);
          canvas.drawPath(
              Path()
                ..moveTo(20.1, 16.6)
                ..lineTo(17.8, 16.6)
                ..quadraticBezierTo(15.7, 17.4, 18.3, 18.5)
                ..quadraticBezierTo(21.1, 19.5, 19.1, 20.4)
                ..lineTo(16.9, 20.4),
              p);
        }
        break;
      case 'RegionMap':
        canvas.drawPath(
            Path()
              ..moveTo(4, 5)
              ..lineTo(9, 3)
              ..lineTo(14, 6)
              ..lineTo(20, 4)
              ..lineTo(20, 19)
              ..lineTo(14, 22)
              ..lineTo(9, 19)
              ..lineTo(4, 21)
              ..close()
              ..moveTo(9, 3)
              ..lineTo(9, 19)
              ..moveTo(14, 6)
              ..lineTo(14, 22),
            p);
        break;
      case 'BoundaryWall':
        canvas.drawRRect(
            RRect.fromRectAndRadius(
                const Rect.fromLTRB(2, 5, 22, 20), const Radius.circular(1.5)),
            p);
        line(2, 10, 22, 10);
        line(2, 15, 22, 15);
        line(8, 5, 8, 10);
        line(16, 5, 16, 10);
        line(12, 10, 12, 15);
        line(8, 15, 8, 20);
        line(16, 15, 16, 20);
        break;
      case 'WaterDrop':
        canvas.drawPath(
            Path()
              ..moveTo(12, 2)
              ..cubicTo(10, 6, 5, 11, 5, 15)
              ..cubicTo(5, 24, 19, 24, 19, 15)
              ..cubicTo(19, 11, 14, 6, 12, 2)
              ..close(),
            p);
        canvas.drawPath(
            Path()
              ..moveTo(8, 15)
              ..quadraticBezierTo(8, 18.5, 11, 19),
            p);
        break;
      case 'AccessibleFacility':
        canvas.drawCircle(const Offset(12, 4), 2, p);
        canvas.drawPath(
            Path()
              ..moveTo(11, 7)
              ..lineTo(12, 13)
              ..lineTo(18, 13)
              ..lineTo(21, 19)
              ..lineTo(23, 18)
              ..moveTo(12, 10)
              ..lineTo(17, 10),
            p);
        canvas.drawArc(const Rect.fromLTRB(3, 9, 16, 22), -.8, 4.5, false, p);
        break;
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _FieldCombinationPainter old) =>
      old.name != name || old.ink != ink;
}
