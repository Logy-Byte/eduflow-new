import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// A single live app with an ephemeral, memory-only picture of the old theme.
/// The provider remains the source of truth; after its theme update reaches
/// this host, the old picture is clipped by an animated organic circle.
class ThemeModeReveal extends StatefulWidget {
  const ThemeModeReveal({
    super.key,
    required this.dark,
    required this.builder,
    this.captureImage,
  });

  final bool dark;

  /// Give the transition time to travel across the screen in either
  /// direction, while staying responsive on slower raster backends.
  static const revealDuration = Duration(milliseconds: 580);
  static const captureBudget = Duration(milliseconds: 72);
  static const fallbackDuration = Duration(milliseconds: 460);

  /// [revealing] disables MaterialApp's simultaneous theme interpolation
  /// while a picture is present, or for an explicitly reduced-motion toggle.
  final Widget Function(BuildContext context, bool revealing) builder;

  /// Allows deterministic frame tests without replacing the actual theme tree.
  @visibleForTesting
  final Future<ui.Image> Function(RenderRepaintBoundary, double)? captureImage;

  static Offset? centerOf(BuildContext? context) {
    final render = context?.findRenderObject();
    if (render is! RenderBox || !render.attached || !render.hasSize)
      return null;
    return render.localToGlobal(render.size.center(Offset.zero));
  }

  /// Use a pointer-down global position when available. Keyboard and assistive
  /// activations fall back to the actual control's center.
  static void runFrom(BuildContext context, VoidCallback toggle,
      {Offset? globalPosition}) {
    final host = context.getInheritedWidgetOfExactType<_RevealScope>()?.host;
    if (host == null) {
      toggle();
      return;
    }
    final media = MediaQuery.maybeOf(context);
    if (media != null &&
        (media.disableAnimations || media.accessibleNavigation)) {
      host._applyWithoutMotion(toggle);
      return;
    }
    unawaited(host._start(globalPosition ?? centerOf(context), toggle,
        media?.devicePixelRatio ?? 1));
  }

  @override
  State<ThemeModeReveal> createState() => _ThemeModeRevealState();
}

/// Does not participate in the gesture arena. The actual Switch/IconButton
/// handles taps, drags, focus, keyboard and semantics exactly as before.
class ThemeRevealTrigger extends StatefulWidget {
  const ThemeRevealTrigger(
      {super.key, required this.onActivate, required this.builder});
  final VoidCallback onActivate;
  final Widget Function(BuildContext context, VoidCallback activate) builder;
  @override
  State<ThemeRevealTrigger> createState() => _ThemeRevealTriggerState();
}

class _ThemeRevealTriggerState extends State<ThemeRevealTrigger> {
  Offset? _lastDown;
  DateTime? _lastDownAt;
  void _activate() {
    final fresh = _lastDownAt != null &&
        DateTime.now().difference(_lastDownAt!) <
            const Duration(milliseconds: 1400);
    final origin = fresh ? _lastDown : null;
    _lastDown = null;
    _lastDownAt = null;
    ThemeModeReveal.runFrom(context, widget.onActivate, globalPosition: origin);
  }

  @override
  Widget build(BuildContext context) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (event) {
          _lastDown = event.position;
          _lastDownAt = DateTime.now();
          // The host can distinguish a deliberate theme reversal from
          // ordinary input that should dismiss a picture of the old UI.
          context
              .getInheritedWidgetOfExactType<_RevealScope>()
              ?.host
              ._themePointer = event.pointer;
        },
        onPointerCancel: (_) {
          _lastDown = null;
          _lastDownAt = null;
        },
        child: widget.builder(context, _activate),
      );
}

class _RevealScope extends InheritedWidget {
  const _RevealScope({required this.host, required super.child});
  final _ThemeModeRevealState host;
  @override
  bool updateShouldNotify(_RevealScope oldWidget) => host != oldWidget.host;
}

enum _RevealPhase { idle, capturing, waitingForTheme, animating }

class _ThemeModeRevealState extends State<ThemeModeReveal>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final _boundaryKey = GlobalKey(debugLabel: 'theme-reveal-source');
  late final _controller =
      AnimationController(vsync: this, duration: ThemeModeReveal.revealDuration)
        ..addStatusListener((status) {
          if (status == AnimationStatus.completed) _finish();
        });
  _RevealPhase _phase = _RevealPhase.idle;
  bool get _busy => _phase != _RevealPhase.idle;
  int _generation = 0;
  ui.Image? _snapshot;
  Offset _origin = Offset.zero;
  bool _sourceDark = false;
  bool _overlayExpanding = true;
  int? _themePointer;
  bool _immediate = false;
  int _immediateGeneration = 0;
  Timer? _waitTimer;
  VoidCallback? _pendingToggle;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  Future<ui.Image> _capture(RenderRepaintBoundary boundary, double ratio) =>
      (widget.captureImage ??
          ((RenderRepaintBoundary b, double r) =>
              b.toImage(pixelRatio: r)))(boundary, ratio);

  Future<void> _start(
      Offset? globalPosition, VoidCallback toggle, double deviceRatio) async {
    if (!mounted) return;
    // Never drop rapid requests. If a capture or pending provider update
    // hasn't settled yet, apply both requested actions without retaining a
    // stale frame. During an active reveal, capture the *composed* frame
    // instead: reversal starts at exactly what the person can currently see.
    if (_busy && _phase != _RevealPhase.animating) {
      _interrupt();
      toggle();
      return;
    }
    final boundary = _boundaryKey.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary ||
        !boundary.attached ||
        !boundary.hasSize ||
        boundary.size.isEmpty) {
      _interrupt();
      toggle();
      return;
    }

    // Freeze only the mask while we take a new bounded picture. The live
    // app is always interactive, and an ordinary navigation tap cancels it.
    if (_phase == _RevealPhase.animating) _controller.stop();
    final generation = ++_generation;
    _sourceDark = widget.dark;
    final captureSize = boundary.size;
    final candidate = globalPosition == null
        ? captureSize.center(Offset.zero)
        : boundary.globalToLocal(globalPosition);
    final captureOrigin = Offset(candidate.dx.clamp(0.0, captureSize.width),
        candidate.dy.clamp(0.0, captureSize.height));
    _pendingToggle = toggle;
    _phase = _RevealPhase.capturing;

    // A bounded retained frame keeps the effect inexpensive on phones.
    // A slower GPU has a little more time to capture than a single frame;
    // if it cannot finish, the live MaterialApp interpolates instead.
    final ratio = math.min(math.min(deviceRatio, .85),
        math.sqrt(420000 / (captureSize.width * captureSize.height)));
    var expired = false;
    ui.Image? picture;
    try {
      picture = await _capture(boundary, ratio).then<ui.Image>((image) {
        if (expired || !mounted || generation != _generation) {
          image.dispose();
          throw StateError('Theme reveal capture superseded');
        }
        return image;
      }).timeout(ThemeModeReveal.captureBudget, onTimeout: () {
        expired = true;
        throw TimeoutException('Theme capture timed out');
      });
    } catch (_) {
      if (mounted && generation == _generation) {
        final action = _takeToggle();
        _finish();
        action?.call();
      }
      return;
    }

    if (!mounted || generation != _generation) {
      picture.dispose();
      return;
    }
    // A theme change initiated elsewhere may have happened during capture.
    // Do not flip it back through a stale pending action.
    if (widget.dark != _sourceDark) {
      picture.dispose();
      _finish();
      return;
    }
    final previous = _snapshot;
    setState(() {
      _snapshot = picture;
      _origin = captureOrigin;
      _overlayExpanding = !_sourceDark;
      _phase = _RevealPhase.waitingForTheme;
    });
    _releaseAfterFrame(previous);
    _controller.value = 0;
    final action = _takeToggle();
    action?.call();
    // AuthProvider's existing persistence happens asynchronously. Never
    // hold input or a screenshot forever if that notification is delayed.
    _waitTimer = Timer(const Duration(milliseconds: 120), () {
      if (mounted &&
          generation == _generation &&
          _phase == _RevealPhase.waitingForTheme) {
        _finish();
      }
    });
  }

  VoidCallback? _takeToggle() {
    final action = _pendingToggle;
    _pendingToggle = null;
    return action;
  }

  @override
  void didUpdateWidget(covariant ThemeModeReveal oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dark == widget.dark || !_busy) return;
    if (_phase == _RevealPhase.waitingForTheme && _snapshot != null) {
      _waitTimer?.cancel();
      _phase = _RevealPhase.animating;
      final generation = _generation;
      // The fresh theme paints underneath the old full-frame picture first.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            generation == _generation &&
            _phase == _RevealPhase.animating) {
          _controller.forward(from: 0);
        }
      });
    } else {
      _finish(rebuild: false);
    }
  }

  void _applyWithoutMotion(VoidCallback toggle) {
    _interrupt();
    if (!mounted) return;
    _immediate = true;
    final generation = ++_immediateGeneration;
    toggle();
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && generation == _immediateGeneration) {
        setState(() => _immediate = false);
      }
    });
  }

  // Pointer input may interrupt the optional picture effect. The underlying
  // app remains live, so a subsequent non-theme tap immediately shows its
  // own result. Theme controls themselves can retarget the retained frame.
  void _onPointerDown(PointerDownEvent event) {
    final onThemeControl = _themePointer == event.pointer;
    _themePointer = null;
    if (!onThemeControl && _busy) _interrupt();
  }

  void _interrupt() {
    if (!_busy || !mounted) return;
    final pending = _takeToggle();
    _finish();
    pending?.call();
  }

  @override
  void didChangeMetrics() {
    if (!_busy || !mounted) return;
    // The prior frame has different physical dimensions after a rotation,
    // keyboard resize or window change; never stretch the retained picture.
    final action = _takeToggle();
    _finish();
    action?.call();
  }

  void _finish({bool rebuild = true}) {
    _generation++;
    _waitTimer?.cancel();
    _waitTimer = null;
    _controller.stop();
    final image = _snapshot;
    _snapshot = null;
    _pendingToggle = null;
    _phase = _RevealPhase.idle;
    if (rebuild && mounted) setState(() {});
    _releaseAfterFrame(image);
  }

  void _releaseAfterFrame(ui.Image? image) {
    if (image == null) return;
    // The prior painter may still be scheduled for paint. Retire the image
    // only once it no longer participates in that frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => image.dispose());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _generation++;
    _waitTimer?.cancel();
    _pendingToggle = null;
    _snapshot?.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _RevealScope(
      host: this,
      child: RepaintBoundary(
        key: _boundaryKey,
        child: Stack(
          fit: StackFit.expand,
          alignment: Alignment.topLeft,
          textDirection: TextDirection.ltr,
          children: [
            Listener(
              behavior: HitTestBehavior.translucent,
              onPointerDown: _onPointerDown,
              child: RepaintBoundary(
                child: widget.builder(context, _snapshot != null || _immediate),
              ),
            ),
            if (_snapshot case final picture?)
              Positioned.fill(
                child: IgnorePointer(
                  child: ExcludeSemantics(
                    child: RepaintBoundary(
                      child: CustomPaint(
                        key: const ValueKey('theme-reveal-overlay'),
                        painter: ThemeRevealMaskPainter(
                          image: picture,
                          origin: _origin,
                          expanding: _overlayExpanding,
                          progress: _controller,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A deterministic, smooth curved boundary, without blur or a second app tree.
/// Dark grows outwards; when switching to light the remaining dark region
/// contracts towards the same kind of pointer origin. The final extent
/// encompasses every screen corner, including an off-center button.
@visibleForTesting
class ThemeRevealMaskPainter extends CustomPainter {
  ThemeRevealMaskPainter({
    required this.image,
    required this.origin,
    required this.expanding,
    required this.progress,
  }) : super(repaint: progress);

  final ui.Image image;
  final Offset origin;
  final bool expanding;
  final Animation<double> progress;

  double fullRadius(Size size) =>
      [
        Offset.zero,
        Offset(size.width, 0),
        Offset(0, size.height),
        Offset(size.width, size.height),
      ].map((corner) => (corner - origin).distance).reduce(math.max) +
      14;

  double radiusAt(Size size, double time) {
    final eased = Curves.easeInOutCubic.transform(time);
    return fullRadius(size) * (expanding ? eased : 1 - eased);
  }

  Path circle(Size size, double time) {
    final radius = radiusAt(size, time);
    // The edge is subtly irregular during motion, not a constantly jittering
    // or expensive effect. At both endpoints it is a true circle.
    final amplitude = math.min(10.0, radius * .055) * math.sin(math.pi * time);
    if (radius <= .01) return Path();
    if (amplitude.abs() < .01) {
      return Path()..addOval(Rect.fromCircle(center: origin, radius: radius));
    }
    const steps = 36;
    final pts = List<Offset>.generate(steps, (i) {
      final theta = 2 * math.pi * i / steps;
      final perturb = math.sin(theta * 3 + time * math.pi) * .62 +
          math.sin(theta * 5 - time * math.pi * .7) * .38;
      final r = radius + perturb * amplitude;
      return origin + Offset(math.cos(theta), math.sin(theta)) * r;
    }, growable: false);
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    // Closed Catmull-Rom to cubic conversion makes the wavy edge smooth.
    for (var i = 0; i < steps; i++) {
      final p0 = pts[(i - 1) % steps],
          p1 = pts[i],
          p2 = pts[(i + 1) % steps],
          p3 = pts[(i + 2) % steps];
      final c1 = p1 + (p2 - p0) / 6;
      final c2 = p2 - (p3 - p1) / 6;
      path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
    }
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final time = progress.value.clamp(0.0, 1.0);
    final boundary = circle(size, time);
    final frame = Offset.zero & size;
    final clip = expanding
        ? (Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(frame)
          ..addPath(boundary, Offset.zero))
        : boundary;
    canvas.save();
    canvas.clipRect(frame);
    canvas.clipPath(clip);
    canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        frame,
        Paint()..filterQuality = FilterQuality.low);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant ThemeRevealMaskPainter oldDelegate) =>
      oldDelegate.image != image ||
      oldDelegate.origin != origin ||
      oldDelegate.expanding != expanding ||
      oldDelegate.progress != progress;
}
