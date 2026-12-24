import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/semantics.dart';

import 'eduflow_icon.dart';
import 'eduflow_toast.dart';

/// Reuses the real reload operation on lists, short/empty directories and
/// non-scrollable module bodies. It does not take ownership of any Scrollable
/// (or its controller, physics, horizontal strip, or pagination).
///
/// A vertical, primary-pointer pull starting at the physical top arms the
/// action. A horizontal gesture or a drag starting in the middle of a list
/// cannot refresh, even after the user reaches the edge. Nested instances
/// delegate to the outer owner so there is only one indicator and request.
class EduFlowPullRefresh extends StatefulWidget {
  const EduFlowPullRefresh({
    super.key,
    required this.onRefresh,
    required this.child,
    this.enabled = true,
  });

  final FutureOr<void> Function() onRefresh;
  final Widget child;
  final bool enabled;

  @override
  State<EduFlowPullRefresh> createState() => _EduFlowPullRefreshState();
}

class _PullRefreshScope extends InheritedWidget {
  const _PullRefreshScope({
    required this.owner,
    required this.enabled,
    required super.child,
  });

  final _EduFlowPullRefreshState owner;
  final bool enabled;
  static _EduFlowPullRefreshState? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PullRefreshScope>()?.owner;

  @override
  bool updateShouldNotify(_PullRefreshScope oldWidget) =>
      owner != oldWidget.owner || enabled != oldWidget.enabled;
}

class _ScrollEdge {
  const _ScrollEdge(this.atTop);
  final bool atTop;
}

class _EduFlowPullRefreshState extends State<EduFlowPullRefresh>
    with SingleTickerProviderStateMixin {
  static const _threshold = 80.0;
  static const _deadZone = 12.0;

  // Notification contexts refer to the actual scrollable viewport. Keeping a
  // snapshot here also remembers a restored position before the first drag.
  final _edges = <BuildContext, _ScrollEdge>{};
  final _refreshing = ValueNotifier<bool>(false);
  late final AnimationController _spin;

  int? _pointer;
  Offset _origin = Offset.zero;
  double _pull = 0;
  bool _blocked = false;
  bool _reducedMotion = false;
  Future<void>? _activeRefresh;

  @override
  void initState() {
    super.initState();
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 820),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    if (reduced != _reducedMotion) {
      _reducedMotion = reduced;
      if (_refreshing.value) {
        if (reduced) {
          _spin.stop();
        } else {
          _spin.repeat();
        }
      }
    }
  }

  @override
  void didUpdateWidget(covariant EduFlowPullRefresh oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.enabled && !widget.enabled) {
      _pointer = null;
      _blocked = false;
      if (!_refreshing.value) _pull = 0;
    }
  }

  bool _atTop(ScrollMetrics metrics) {
    // For reversed vertical lists the physical top is the maximum extent.
    return metrics.axisDirection == AxisDirection.up
        ? metrics.pixels >= metrics.maxScrollExtent - 1.5
        : metrics.pixels <= metrics.minScrollExtent + 1.5;
  }

  void _remember(BuildContext? scrollContext, ScrollMetrics metrics) {
    if (scrollContext == null || metrics.axis != Axis.vertical) return;
    _edges.removeWhere((c, _) => !c.mounted);
    _edges[scrollContext] = _ScrollEdge(_atTop(metrics));
  }

  bool _contains(BuildContext context, Offset point) {
    if (!context.mounted) return false;
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize || !box.attached) return false;
    return (Offset.zero & box.size).contains(box.globalToLocal(point));
  }

  bool _metrics(ScrollMetricsNotification n) {
    _remember(n.context, n.metrics);
    return false;
  }

  bool _notify(ScrollNotification n) {
    _remember(n.context, n.metrics);
    if (_pointer == null || _blocked) return false;
    if (n is ScrollStartNotification && n.dragDetails != null) {
      // Horizontal tabs, charts and timetables always keep their own gesture.
      if (n.metrics.axis == Axis.horizontal || !_atTop(n.metrics)) {
        _block();
      }
    }
    return false;
  }

  void _block() {
    _blocked = true;
    if (_pull != 0 && mounted) setState(() => _pull = 0);
  }

  void _down(PointerDownEvent event) {
    if (!widget.enabled) return;
    if (_pointer != null) {
      // Multi-touch/pinch or two-finger trackpad simulation is not refresh.
      _block();
      return;
    }
    if (_refreshing.value ||
        (event.kind == PointerDeviceKind.mouse &&
            event.buttons != kPrimaryMouseButton)) {
      return;
    }
    _pointer = event.pointer;
    _origin = event.position;
    _blocked = false;
    _edges.removeWhere((c, _) => !c.mounted);
    // A fixed search/control header can still initiate a refresh. However,
    // if a vertical list beneath it has scrolled away from its top, preserve
    // that list's place and don't arm a refresh from its header.
    final containing = _edges.entries
        .where((e) => _contains(e.key, event.position))
        .toList(growable: false);
    final relevant = containing.isEmpty ? _edges.entries : containing;
    _blocked = relevant.any((e) => !e.value.atTop);
  }

  void _move(PointerMoveEvent event) {
    if (event.pointer != _pointer || _blocked || _refreshing.value) return;
    final delta = event.position - _origin;
    if (delta.dy < -_deadZone ||
        (delta.dx.abs() > _deadZone && delta.dx.abs() > delta.dy.abs() * 1.2)) {
      _block();
      return;
    }
    final distance = delta.dy > delta.dx.abs() * 1.25
        ? ((delta.dy - _deadZone) / (_threshold - _deadZone))
            .clamp(0.0, 1.25)
            .toDouble()
        : 0.0;
    if (distance != _pull) setState(() => _pull = distance);
  }

  void _finish(PointerEvent event, {bool cancelled = false}) {
    if (event.pointer != _pointer) return;
    final armed = !cancelled && !_blocked && _pull >= 1 && !_refreshing.value;
    _pointer = null;
    _blocked = false;
    if (armed) {
      // This is deliberately not awaited by the pointer dispatcher. The
      // returned future is shared with all explicit refresh actions.
      unawaited(refresh());
    } else if (_pull != 0) {
      setState(() => _pull = 0);
    }
  }

  Future<void> refresh() {
    if (_activeRefresh != null) return _activeRefresh!;
    if (!widget.enabled) return Future<void>.value();
    // Allocate the shared future before invoking the client callback so a
    // synchronous or re-entrant caller cannot start a second request.
    final completion = Completer<void>();
    _activeRefresh = completion.future;
    if (!mounted) {
      _activeRefresh = null;
      completion.complete();
      return completion.future;
    }
    _refreshing.value = true;
    setState(() => _pull = 1);
    if (!_reducedMotion) _spin.repeat();
    unawaited(() async {
      try {
        await widget.onRefresh();
      } catch (_) {
        // The normal module loads manage their own detail-specific errors;
        // should a custom caller throw, leave the UI usable and give feedback.
        if (mounted) {
          EduFlowToast.showError(context, 'Could not refresh. Try again.');
        }
      } finally {
        if (mounted) {
          _spin.stop();
          _refreshing.value = false;
          setState(() => _pull = 0);
        }
        _activeRefresh = null;
        completion.complete();
      }
    }());
    return completion.future;
  }

  @override
  void dispose() {
    _edges.clear();
    _spin.dispose();
    _refreshing.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_PullRefreshScope.of(context) != null) return widget.child;

    final active = _refreshing.value;
    final visible = active || _pull > 0.04;
    final progress = _pull.clamp(0.0, 1.0).toDouble();
    final motion =
        _reducedMotion ? Duration.zero : const Duration(milliseconds: 160);
    return _PullRefreshScope(
      owner: this,
      enabled: widget.enabled,
      child: CallbackShortcuts(
        bindings: {
          if (widget.enabled)
            const SingleActivator(LogicalKeyboardKey.keyR, alt: true): () {
              unawaited(refresh());
            },
        },
        child: Semantics(
          customSemanticsActions: {
            if (widget.enabled)
              const CustomSemanticsAction(label: 'Refresh'): () {
                unawaited(refresh());
              },
          },
          child: Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: _down,
            onPointerMove: _move,
            onPointerUp: _finish,
            onPointerCancel: (event) => _finish(event, cancelled: true),
            child: NotificationListener<ScrollMetricsNotification>(
              onNotification: _metrics,
              child: NotificationListener<ScrollNotification>(
                onNotification: _notify,
                child: Stack(
                  fit: StackFit.passthrough,
                  children: [
                    widget.child,
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(
                        child: ExcludeSemantics(
                          excluding: !visible,
                          child: Center(
                            child: Transform.translate(
                              offset: Offset(0, -9 + 23 * progress),
                              child: AnimatedOpacity(
                                opacity: visible ? 1 : 0,
                                duration: motion,
                                child: AnimatedScale(
                                  scale: visible
                                      ? (_reducedMotion
                                          ? 1
                                          : .86 + .14 * progress)
                                      : .86,
                                  duration: motion,
                                  curve: Curves.easeOutCubic,
                                  child: _RefreshPuck(
                                    progress: progress,
                                    active: active,
                                    reducedMotion: _reducedMotion,
                                    spin: _spin,
                                  ),
                                ),
                              ),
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

/// The quiet, keyboard-accessible alternative to pulling. Place this in the
/// refresh owner's subtree (for example an AppBar or a small header strip).
/// It runs the exact same coalesced operation, never a second direct reload.
class EduFlowPullRefreshAction extends StatelessWidget {
  const EduFlowPullRefreshAction({super.key, this.tooltip = 'Refresh'});

  final String tooltip;

  @override
  Widget build(BuildContext context) {
    final owner = _PullRefreshScope.of(context);
    if (owner == null) return const SizedBox.shrink();
    return ValueListenableBuilder<bool>(
      valueListenable: owner._refreshing,
      builder: (context, busy, _) => SizedBox.square(
        dimension: 48,
        child: IconButton(
          tooltip: tooltip,
          onPressed: busy || !owner.widget.enabled
              ? null
              : () {
                  unawaited(owner.refresh());
                },
          style: IconButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
            shape: const CircleBorder(),
          ),
          icon: EduFlowIcon(
            Icons.refresh_rounded,
            size: 19,
            color: busy ? Theme.of(context).colorScheme.onSurfaceVariant : null,
          ),
        ),
      ),
    );
  }
}

/// A compact, bespoke orbit with a rotating arrow during refresh rather than
/// the stock raised Material spinner. No external brand glyphs are reused.
class _RefreshPuck extends StatelessWidget {
  const _RefreshPuck({
    required this.progress,
    required this.active,
    required this.reducedMotion,
    required this.spin,
  });

  final double progress;
  final bool active;
  final bool reducedMotion;
  final Animation<double> spin;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      key: const ValueKey('eduflow-pull-refresh-indicator'),
      label: active
          ? 'Refreshing'
          : progress >= 1
              ? 'Release to refresh'
              : 'Pull down to refresh',
      liveRegion: active || progress >= 1,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: colors.surface,
          shape: BoxShape.circle,
          border:
              Border.all(color: colors.outlineVariant.withValues(alpha: .8)),
          boxShadow: [
            BoxShadow(
              color: colors.shadow.withValues(alpha: dark ? .25 : .13),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: AnimatedBuilder(
          animation: spin,
          builder: (_, __) {
            final angle = reducedMotion
                ? 0.0
                : active
                    ? spin.value * 2 * math.pi
                    : progress * math.pi * 1.15;
            return CustomPaint(
              painter: _OrbitPainter(
                color: colors.primary,
                rail: colors.outlineVariant.withValues(alpha: .55),
                progress: active ? .78 : progress,
                angle: active ? angle : 0,
              ),
              child: Center(
                child: Transform.rotate(
                  angle: angle,
                  child: EduFlowIcon(
                    active || progress >= 1
                        ? Icons.refresh_rounded
                        : Icons.arrow_downward_rounded,
                    color: colors.primary,
                    size: 16,
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _OrbitPainter extends CustomPainter {
  const _OrbitPainter({
    required this.color,
    required this.rail,
    required this.progress,
    required this.angle,
  });

  final Color color, rail;
  final double progress, angle;

  @override
  void paint(Canvas canvas, Size size) {
    final ring = Rect.fromCircle(
      center: size.center(Offset.zero),
      radius: 15,
    );
    final base = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round;
    canvas.drawOval(ring, base..color = rail);
    if (progress > 0) {
      canvas.drawArc(ring, -math.pi / 2 + angle, math.pi * 2 * progress, false,
          base..color = color);
    }
  }

  @override
  bool shouldRepaint(_OrbitPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.angle != angle ||
      oldDelegate.color != color ||
      oldDelegate.rail != rail;
}
