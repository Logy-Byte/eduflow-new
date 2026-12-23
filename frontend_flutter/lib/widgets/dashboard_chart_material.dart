import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Lightweight, prismatic chart material. Lighting changes only appearance:
/// the top/bar endpoint and angular sweep remain the exact data coordinate.
/// One gradient shader per face, no blur, saveLayer, raster assets or timers.
abstract final class DashboardChartMaterial {
  static Color light(Color base, [double strength = .32]) =>
      Color.lerp(base, Colors.white.withValues(alpha: base.a), strength)!;

  static Color shade(Color base, [double strength = .27]) =>
      Color.lerp(base, Colors.black.withValues(alpha: base.a), strength)!;

  /// Cross-sectional lighting makes a rounded bar read like a cylinder.
  static LinearGradient cylindrical(Color base, {bool horizontal = false}) =>
      LinearGradient(
        begin: horizontal ? Alignment.topCenter : Alignment.centerLeft,
        end: horizontal ? Alignment.bottomCenter : Alignment.centerRight,
        colors: [
          shade(base, .16),
          light(base, .48),
          light(base, .12),
          base,
          shade(base, .32),
        ],
        stops: const [0, .19, .43, .73, 1],
      );

  static BoxDecoration barDecoration(Color base,
          {bool horizontal = false, BorderRadius? radius}) =>
      BoxDecoration(
          color: base,
          gradient: cylindrical(base, horizontal: horizontal),
          borderRadius: radius ?? BorderRadius.circular(8));

  /// A rounded bar is entirely inside its quantitative bounds. Its curved cap
  /// is a sheen (not an extra ellipse that would raise the data point).
  static void bar(Canvas canvas, Rect rect, Color base, {double radius = 7}) {
    if (rect.isEmpty) return;
    final r = math.min(radius, math.min(rect.width, rect.height) / 2);
    final shape = RRect.fromRectAndRadius(rect, Radius.circular(r));
    canvas.drawRRect(
        shape, Paint()..shader = cylindrical(base).createShader(rect));
    if (rect.height > 8 && rect.width > 8) {
      final glint = RRect.fromRectAndRadius(
          Rect.fromLTWH(rect.left + rect.width * .18, rect.top + 2,
              rect.width * .10, rect.height - 4),
          const Radius.circular(3));
      canvas.drawRRect(
          glint, Paint()..color = Colors.white.withValues(alpha: .13));
    }
  }

  /// Face and a small amount of depth, drawn in-place. The face's outer edge
  /// is the canonical radius and its arc retains the original angular span.
  static void arc(Canvas canvas, Rect rect, double start, double sweep,
      double stroke, Color base,
      {double depth = 2, bool round = true, bool recessed = false}) {
    if (rect.isEmpty || sweep <= 0 || stroke <= 0) return;
    final cap = round ? StrokeCap.round : StrokeCap.butt;
    final face = rect.inflate(stroke / 2);
    final innerFraction =
        ((rect.width / 2 - stroke / 2) / (face.width / 2)).clamp(0.0, 1.0);
    final band = math.max(.001, 1 - innerFraction);
    final brush = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = cap;
    // One offset edge, with the same sweep and without any blur.
    if (depth > 0) {
      canvas.drawArc(rect.shift(Offset(0, depth)), start, sweep, false,
          brush..color = shade(base, recessed ? .14 : .4));
    }
    brush.shader = RadialGradient(colors: [
      base,
      shade(base, recessed ? .15 : .26),
      light(base, recessed ? .08 : .32),
      base,
      shade(base, recessed ? .10 : .22),
    ], stops: [
      0,
      innerFraction,
      innerFraction + band * .26,
      innerFraction + band * .74,
      1
    ]).createShader(face);
    canvas.drawArc(rect, start, sweep, false, brush);
    brush.shader = null;
    brush
      ..strokeWidth = .9
      ..color = light(base, .28).withValues(alpha: recessed ? .33 : .75);
    canvas.drawArc(rect.deflate(stroke * .11), start, sweep, false, brush);
  }

  /// Small, spherical markers remain centered on their exact data coordinate.
  static void point(Canvas canvas, Offset center, double radius, Color base) {
    final bounds = Rect.fromCircle(center: center, radius: radius);
    canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = RadialGradient(
              center: const Alignment(-.38, -.48),
              radius: .92,
              colors: [light(base, .64), base, shade(base, .34)],
              stops: const [0, .49, 1]).createShader(bounds));
  }

  static BoxDecoration pointDecoration(Color base) => BoxDecoration(
      color: base,
      shape: BoxShape.circle,
      gradient: RadialGradient(
          center: const Alignment(-.4, -.48),
          radius: .95,
          colors: [light(base, .66), base, shade(base, .34)],
          stops: const [0, .49, 1]));

  static LinearGradient tileLighting(Color base, {bool empty = false}) =>
      LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            light(base, empty ? .035 : .12),
            base,
            shade(base, empty ? .025 : .1),
          ],
          stops: const [
            0,
            .43,
            1
          ]);
}
