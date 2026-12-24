import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Original campus environment: the terrain and school/foreground geometry
/// are pre-rendered as two compact transparent layers. Clouds, birds and
/// windmills remain independent native animation, restoring the living scene.
class DashboardReferenceScene extends StatelessWidget {
  static String phaseName(DateTime now) => now.hour >= 6 && now.hour < 12
      ? 'morning'
      : now.hour >= 12 && now.hour < 17
          ? 'afternoon'
          : now.hour >= 17 && now.hour < 20
              ? 'evening'
              : 'night';
  static List<AssetImage> providersFor(DateTime now, bool dark,
      {bool mobile = false}) {
    final base =
        'assets/illustrations/campus/layers/${mobile ? 'mobile/' : ''}${phaseName(now)}${dark ? '-dark' : ''}';
    return [AssetImage('$base-terrain.webp'), AssetImage('$base-campus.webp')];
  }

  final bool dark;
  final DateTime now;
  final Animation<double> motion;
  final ValueListenable<double> depth;
  const DashboardReferenceScene({
    super.key,
    required this.dark,
    required this.now,
    required this.motion,
    required this.depth,
  });
  @override
  Widget build(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final phase = now.hour >= 6 && now.hour < 12
        ? 0
        : now.hour >= 12 && now.hour < 17
            ? 1
            : now.hour >= 17 && now.hour < 20
                ? 2
                : 3;
    final sky = _sky(phase, dark), horizon = _horizon(phase, dark);
    final fog = phase == 3
        ? _c(0x182e47)
        : phase == 0
            ? _c(0xffe5cd)
            : phase == 2
                ? _c(0xffddca)
                : _c(0xeaf5fe);
    return ExcludeSemantics(
        child: IgnorePointer(child: LayoutBuilder(builder: (context, c) {
      final size = Size(c.maxWidth, c.maxHeight);
      final layers = providersFor(now, dark, mobile: size.width < 700);
      final scale = _sceneScale(size);
      return ClipRect(
          child: Stack(fit: StackFit.expand, children: [
        DecoratedBox(
            decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [sky, Color.lerp(sky, horizon, .5)!, horizon],
                    stops: const [0, .45, 1]))),
        Positioned(
            right: 0,
            bottom: 0,
            width: 1000 * scale,
            height: 493 * scale,
            child: RepaintBoundary(
              child: _CampusLayerEdge(
                fadeLeft: size.width > 1000 * scale + 1,
                child: Stack(fit: StackFit.expand, children: [
                  Image(
                      key: const ValueKey('campus-terrain-layer'),
                      image: layers[0],
                      fit: BoxFit.fill,
                      filterQuality: FilterQuality.low,
                      gaplessPlayback: true,
                      excludeFromSemantics: true),
                  Image(
                      key: const ValueKey('campus-school-layer'),
                      image: layers[1],
                      fit: BoxFit.fill,
                      filterQuality: FilterQuality.low,
                      gaplessPlayback: true,
                      excludeFromSemantics: true),
                ]),
              ),
            )),
        // A soft gradient over distant left-side terrain provides readable text,
        // without covering the school or introducing a hard scene seam.
        DecoratedBox(
            decoration: BoxDecoration(
                gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
              fog.withValues(alpha: .66),
              fog.withValues(alpha: .30),
              fog.withValues(alpha: 0)
            ],
                    stops: const [
              0,
              .24,
              .56
            ]))),
        RepaintBoundary(
            child: CustomPaint(
                key: const ValueKey('campus-motion-overlay'),
                willChange: !reduced,
                painter:
                    _CampusAtmosphere(dark, phase, motion, depth, reduced))),
      ]));
    })));
  }
}

/// The image layers are static, so the edge blend is cached with the
/// surrounding repaint boundary rather than recomputed on every motion frame.
class _CampusLayerEdge extends StatelessWidget {
  const _CampusLayerEdge({required this.fadeLeft, required this.child});
  final bool fadeLeft;
  final Widget child;

  @override
  Widget build(BuildContext context) => fadeLeft
      ? ShaderMask(
          key: const ValueKey('campus-wide-edge-blend'),
          blendMode: BlendMode.dstIn,
          shaderCallback: (bounds) => const LinearGradient(
            colors: [Colors.transparent, Colors.white],
            stops: [0, .25],
          ).createShader(bounds),
          child: child,
        )
      : child;
}

Color _c(int rgb) => Color(0xff000000 | rgb);
Color _shade(Color c, bool dark, [double factor = .36]) =>
    dark ? Color.lerp(c, const Color(0xff1e3046), factor)! : c;
double _sceneScale(Size s) => s.width < 700
    ? math.min(s.width / 680, s.height / 493)
    : math.min(s.width / 1000, s.height / 438);
void _sceneTransform(Canvas c, Size s) {
  final scale = _sceneScale(s);
  c.translate(s.width - 1000 * scale, s.height - 493 * scale);
  c.scale(scale, scale * 493 / 440);
}

void _poly(Canvas c, List<Offset> pts, Color color) {
  final p = Path()..addPolygon(pts, true);
  c.drawPath(p, Paint()..color = color);
}

Color _sky(int phase, bool dark) => _c(phase == 3
    ? 0x142b45
    : phase == 0
        ? 0xf1b17c
        : phase == 2
            ? 0xf6b486
            : dark
                ? 0x43698b
                : 0x86c2f2);
Color _horizon(int phase, bool dark) => _c(phase == 3
    ? 0x405b75
    : phase == 0
        ? 0xffe2bb
        : phase == 2
            ? 0xffd6ad
            : dark
                ? 0x8cabb8
                : 0xe8f6fe);
bool _dim(bool dark, int phase) => dark || phase == 3;

class _CampusAtmosphere extends CustomPainter {
  final bool dark, reduced;
  final int phase;
  final Animation<double> motion;
  final ValueListenable<double> depth;
  _CampusAtmosphere(
      this.dark, this.phase, this.motion, this.depth, this.reduced)
      : super(repaint: reduced ? null : Listenable.merge([motion, depth]));
  @override
  void paint(Canvas c, Size size) {
    if (size.isEmpty) return;
    c.save();
    _sceneTransform(c, size);
    final t = reduced ? 0.0 : motion.value;
    final drift = math.sin(t * math.pi * 2) * 8;
    final parallax = reduced ? 0.0 : depth.value.clamp(0, 120) * .035;
    final cloud =
        _shade(_c(0xfff6e6), _dim(dark, phase), .65).withValues(alpha: .87);
    for (final q in [
      (333.0, 58.0, .66),
      (574.0, 93.0, .72),
      (790.0, 77.0, .73),
      (958.0, 89.0, 1.05)
    ]) {
      c.save();
      c.translate(q.$1 + drift * q.$3, q.$2 + parallax);
      c.scale(q.$3);
      final p = Path()
        ..moveTo(-48, 8)
        ..cubicTo(-48, -3, -36, -7, -29, -4)
        ..cubicTo(-29, -17, -14, -21, -6, -12)
        ..cubicTo(2, -31, 23, -25, 28, -10)
        ..cubicTo(41, -15, 49, -8, 50, 0)
        ..cubicTo(62, 0, 64, 10, 52, 12)
        ..lineTo(-38, 12)
        ..close();
      c.drawPath(p, Paint()..color = cloud.withValues(alpha: .68));
      c.restore();
    }
    if (phase != 3) {
      for (final q in [
        (663.0, 74.0, .6),
        (674.0, 86.0, .5),
        (704.0, 65.0, 1.0)
      ]) {
        final x = q.$1 + math.sin(t * math.pi * 2) * 18 * q.$3,
            y = q.$2 + math.cos(t * math.pi * 2 + q.$1) * 5;
        c.save();
        c.translate(x, y);
        c.scale(q.$3);
        final wing = 3 + math.sin(t * math.pi * 8 + q.$1) * 4;
        final bird = Path()
          ..moveTo(-13, -wing)
          ..quadraticBezierTo(-7, -wing - 4, 0, 0)
          ..quadraticBezierTo(6, -wing - 4, 13, -wing);
        c.drawPath(
            bird,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeWidth = 1.8
              ..color = _c(0x375365));
        c.restore();
      }
    }
    // Tower anchored into each ridge; only the blades rotate.
    for (final q in [
      (524.0, 165.0, 32.0),
      (786.0, 137.0, 45.0),
      (928.0, 178.0, 50.0)
    ]) {
      final x = q.$1, b = q.$2, h = q.$3, hub = Offset(x, b - h);
      final white = _shade(_c(0xf1f4e8), _dim(dark, phase), .38);
      _poly(
          c,
          [
            Offset(x - 2.3, b),
            Offset(x - .9, b - h),
            Offset(x + .9, b - h),
            Offset(x + 2.3, b)
          ],
          white);
      c.drawCircle(hub, 2.8, Paint()..color = white);
      for (var j = 0; j < 3; j++) {
        final a = t * 2 * math.pi + j * 2 * math.pi / 3 + .3;
        final dir = Offset(math.cos(a), math.sin(a)),
            perp = Offset(-dir.dy, dir.dx);
        _poly(
            c,
            [
              hub,
              hub + dir * h * .28 + perp * 2.7,
              hub + dir * h * .46,
              hub + dir * h * .17 - perp * 1.1
            ],
            white);
      }
    }
    c.restore();
  }

  @override
  bool shouldRepaint(covariant _CampusAtmosphere old) =>
      old.dark != dark ||
      old.phase != phase ||
      old.motion != motion ||
      old.depth != depth ||
      old.reduced != reduced;
}
