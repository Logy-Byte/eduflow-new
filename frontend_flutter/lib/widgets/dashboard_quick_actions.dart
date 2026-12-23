import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Presentation-only action; visibility and destinations are owned by the caller.
class DashboardAction {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const DashboardAction(
      {required this.label, required this.icon, required this.onTap});
}

/// Anchored quick-action fan for dashboard Scaffold.floatingActionButton.
/// A modal overlay keeps the dashboard and bottom navigation untouched.
class DashboardQuickActions extends StatefulWidget {
  final List<DashboardAction> actions;
  const DashboardQuickActions({super.key, required this.actions});

  @override
  State<DashboardQuickActions> createState() => _DashboardQuickActionsState();
}

class _DashboardQuickActionsState extends State<DashboardQuickActions>
    with WidgetsBindingObserver {
  final _anchor = GlobalKey();
  final _focus = FocusNode(debugLabel: 'Dashboard quick actions');
  OverlayEntry? _overlay;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeMetrics() {
    // A resized/rotated viewport may move the Scaffold FAB. Reopen to re-anchor.
    _removeOverlay(restoreFocus: false);
  }

  @override
  void didUpdateWidget(covariant DashboardQuickActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_overlay != null &&
        (oldWidget.actions.length != widget.actions.length ||
            Iterable<int>.generate(widget.actions.length).any((i) =>
                oldWidget.actions[i].label != widget.actions[i].label))) {
      _removeOverlay(restoreFocus: false);
    }
  }

  void _removeOverlay({bool restoreFocus = true, DashboardAction? selected}) {
    final old = _overlay;
    _overlay = null;
    old?.remove();
    old?.dispose();
    if (restoreFocus && selected == null && mounted) _focus.requestFocus();
    if (selected != null && mounted) {
      // Use the current callback from the caller, not a potentially stale closure.
      for (final action in widget.actions) {
        if (action.label == selected.label) {
          action.onTap();
          break;
        }
      }
    }
  }

  void _show() {
    if (_overlay != null || widget.actions.isEmpty) return;
    final overlay = Overlay.of(context, rootOverlay: true);
    final anchor = _anchor.currentContext?.findRenderObject();
    final overlayBox = overlay.context.findRenderObject();
    if (anchor is! RenderBox || overlayBox is! RenderBox || !anchor.hasSize)
      return;
    final origin = overlayBox.globalToLocal(anchor.localToGlobal(Offset.zero));
    final rect = origin & anchor.size;
    final theme = Theme.of(context);
    final media = MediaQuery.of(context);
    final actions = List<DashboardAction>.unmodifiable(widget.actions);
    _overlay = OverlayEntry(
        builder: (_) => Theme(
              data: theme,
              child: MediaQuery(
                  data: media,
                  child: _QuickActionFan(
                    anchor: rect,
                    actions: actions,
                    onClosed: (selected) => _removeOverlay(selected: selected),
                  )),
            ));
    // Clear a tooltip that was already visible under the mouse before opening.
    Tooltip.dismissAllToolTips();
    overlay.insert(_overlay!);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _removeOverlay(restoreFocus: false);
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.actions.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      key: _anchor,
      width: 56,
      height: 56,
      child: FloatingActionButton(
        key: const ValueKey('dashboard-quick-actions-open'),
        shape: const CircleBorder(),
        heroTag: null,
        focusNode: _focus,
        tooltip: 'Quick actions',
        onPressed: _show,
        child: const EduFlowIcon(Icons.add_rounded, size: 30),
      ),
    );
  }
}

class _DismissQuickActions extends Intent {
  const _DismissQuickActions();
}

class _QuickActionFan extends StatefulWidget {
  final Rect anchor;
  final List<DashboardAction> actions;
  final ValueChanged<DashboardAction?> onClosed;
  const _QuickActionFan(
      {required this.anchor, required this.actions, required this.onClosed});

  @override
  State<_QuickActionFan> createState() => _QuickActionFanState();
}

class _QuickActionFanState extends State<_QuickActionFan>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_handleKey);
    _motion = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 240),
        reverseDuration: const Duration(milliseconds: 160));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _motion.value = 1;
    } else if (_motion.status == AnimationStatus.dismissed && !_closing) {
      _motion.forward();
    }
  }

  Future<void> _close([DashboardAction? selected]) async {
    if (_closing) return;
    _closing = true;
    // An action navigates immediately; waiting for the overlay to reverse
    // before firing the callback makes the control feel unresponsive.
    if (selected != null) {
      if (mounted) widget.onClosed(selected);
      return;
    }
    if (!MediaQuery.disableAnimationsOf(context)) await _motion.reverse();
    if (mounted) widget.onClosed(null);
  }

  bool _handleKey(KeyEvent event) {
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.escape) {
      _close();
      return true;
    }
    return false;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_handleKey);
    _motion.dispose();
    super.dispose();
  }

  // Three compressed, vertically stretched concentric arcs. Validate the
  // complete label rectangles, not just circles, before presenting any cell.
  List<({Rect rect, double radiusX, double radiusY, double angle, int band})>
      _arcPositions(Rect fab, Rect bounds, double width, double height,
          double circle, bool rtl, int count) {
    final sign = rtl ? 1.0 : -1.0;
    const angleSets = [
      [
        [20.0, 85.0],
        [10.0, 50.0, 90.0],
        [10.0, 35.0, 60.0, 85.0]
      ],
      [
        [25.0, 90.0],
        [15.0, 50.0, 85.0],
        [10.0, 35.0, 60.0, 85.0]
      ],
      [
        [20.0, 75.0],
        [10.0, 40.0, 70.0],
        [30.0, 50.0, 70.0, 90.0]
      ],
    ];
    const radiusSets = [
      [81.0, 157.0, 233.0],
      [81.0, 157.0, 233.0],
      [100.0, 170.0, 237.0]
    ];
    for (final yStretch in [1.0, 1.05, 1.10, 1.15, 1.20, 1.30, 1.45]) {
      for (var template = 0; template < angleSets.length; template++) {
        final result = <({
          Rect rect,
          double radiusX,
          double radiusY,
          double angle,
          int band
        })>[];
        var valid = true;
        for (var band = 0; band < 3 && valid; band++) {
          final rx = radiusSets[template][band] * width / 64;
          final ry = radiusSets[template][band] *
              math.max(width / 64, height / 74) *
              yStretch;
          for (final degrees in angleSets[template][band]) {
            if (result.length >= count) return result;
            final angle = degrees * math.pi / 180;
            final center = Offset(fab.center.dx + sign * rx * math.cos(angle),
                fab.center.dy - ry * math.sin(angle));
            final rect = Rect.fromLTWH(
                center.dx - width / 2, center.dy - circle / 2, width, height);
            if (!bounds.contains(rect.topLeft) ||
                !bounds.contains(rect.bottomRight - const Offset(.01, .01)) ||
                rect.inflate(1).overlaps(fab) ||
                result
                    .any((p) => p.rect.inflate(1).overlaps(rect.inflate(1)))) {
              valid = false;
              break;
            }
            result.add((
              rect: rect,
              radiusX: rx,
              radiusY: ry,
              angle: angle,
              band: band
            ));
          }
        }
        if (valid && result.length == count) return result;
      }
    }

    return const [];
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final media = MediaQuery.of(context);
    final rtl = Directionality.of(context) == TextDirection.rtl;
    return Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.escape): _DismissQuickActions()
      },
      child: Actions(
        actions: {
          _DismissQuickActions:
              CallbackAction<_DismissQuickActions>(onInvoke: (_) {
            _close();
            return null;
          })
        },
        child: FocusScope(
            autofocus: true,
            child: LayoutBuilder(builder: (context, constraints) {
              final w = constraints.maxWidth;
              final h = constraints.maxHeight;
              final a = widget.anchor;
              final safeLeft = media.padding.left + 8.0;
              final safeRight = w - media.padding.right - 8.0;
              const cellWidth = 64.0;
              const circle = 44.0;
              final labelScale = media.textScaler.scale(11) / 11;
              final rowHeight =
                  circle + 4 + math.max(26.0, 2 * 12 * labelScale + 2);
              final baseBottom =
                  math.min(a.bottom - 2, h - media.padding.bottom - 8);
              final contentTop = media.padding.top + 8;
              final area =
                  Rect.fromLTRB(safeLeft, contentTop, safeRight, baseBottom);
              final visible = widget.actions;
              final cells = _arcPositions(
                  a, area, cellWidth, rowHeight, circle, rtl, visible.length);
              // Exceptionally short/large-text viewports use one scrollable
              // overlay, never a second page or a different navigation route.
              final short = cells.length != visible.length;
              return Stack(children: [
                // A single clipped backdrop blur samples only the dashboard
                // behind the fan. No dimming color, and no per-tile filter.
                Positioned.fill(
                    child: IgnorePointer(
                        child: ClipRect(
                            child: AnimatedBuilder(
                                animation: _motion,
                                builder: (_, __) {
                                  final sigma = 7.0 *
                                      Curves.easeInOut.transform(_motion.value);
                                  return BackdropFilter(
                                      enabled: sigma > .01,
                                      filter: ImageFilter.blur(
                                          sigmaX: sigma, sigmaY: sigma),
                                      child: const SizedBox.expand());
                                })))),
                // Transparent modal barrier still traps outside taps and
                // preserves the accessible dismiss action above the blur.
                Positioned.fill(
                    child: ModalBarrier(
                  dismissible: true,
                  semanticsLabel: 'Dismiss quick actions',
                  onDismiss: () => _close(),
                )),
                if (short)
                  Positioned(
                    top: contentTop,
                    left: safeLeft,
                    right: w - safeRight,
                    bottom: math.max(media.padding.bottom + 8,
                        math.min(h - a.top + 8, h - contentTop - 144)),
                    child: Material(
                      color: scheme.surface,
                      borderRadius: BorderRadius.circular(16),
                      elevation: 8,
                      child: Column(children: [
                        Expanded(
                            child: GridView.builder(
                                padding: const EdgeInsets.all(10),
                                itemCount: widget.actions.length,
                                gridDelegate:
                                    SliverGridDelegateWithMaxCrossAxisExtent(
                                        maxCrossAxisExtent: 100,
                                        mainAxisExtent: rowHeight),
                                itemBuilder: (_, i) => _actionTile(
                                    widget.actions[i], scheme,
                                    circle: circle, width: cellWidth))),
                      ]),
                    ),
                  )
                else ...[
                  Positioned.fill(
                      child: IgnorePointer(
                          child: AnimatedBuilder(
                              animation: _motion,
                              builder: (_, __) => CustomPaint(
                                  painter: _FanArcPainter(
                                      center: a.center,
                                      cells: cells,
                                      rtl: rtl,
                                      progress: _motion.value,
                                      color: scheme.primary))))),
                  for (var i = 0; i < cells.length; i++)
                    Positioned.fromRect(
                      key: ValueKey('dashboard-fan-cell-${visible[i].label}'),
                      rect: cells[i].rect,
                      child: AnimatedBuilder(
                          animation: _motion,
                          builder: (context, child) {
                            final delay = math.min(.47, i * .052);
                            final t = Curves.easeOutCubic.transform(
                                ((_motion.value - delay) / (1 - delay))
                                    .clamp(0.0, 1.0));
                            final cell = cells[i];
                            final dx = a.center.dx - cell.rect.center.dx;
                            final dy =
                                a.center.dy - (cell.rect.top + circle / 2);
                            return IgnorePointer(
                                ignoring: t < .8 || _closing,
                                child: Opacity(
                                    opacity: t,
                                    child: Transform.translate(
                                        offset:
                                            Offset(dx * (1 - t), dy * (1 - t)),
                                        child: Transform.scale(
                                            scale: .52 + .48 * t,
                                            alignment: Alignment.topCenter,
                                            child: child))));
                          },
                          child: _actionTile(visible[i], scheme,
                              circle: circle, width: cellWidth)),
                    ),
                ],
                Positioned(
                    left: a.left,
                    top: a.top,
                    width: a.width,
                    height: a.height,
                    // The open fan already communicates the close state. Keep
                    // a real accessible button without a hover bubble covering labels.
                    child: Semantics(
                        label: 'Close quick actions',
                        button: true,
                        onTap: () => _close(),
                        excludeSemantics: true,
                        child: FloatingActionButton(
                            key:
                                const ValueKey('dashboard-quick-actions-close'),
                            shape: const CircleBorder(),
                            heroTag: null,
                            onPressed: () => _close(),
                            child: AnimatedBuilder(
                                animation: _motion,
                                builder: (_, child) => Transform.rotate(
                                    angle: math.pi / 4 * _motion.value,
                                    child: child),
                                child: const EduFlowIcon(Icons.add_rounded,
                                    size: 30))))),
              ]);
            })),
      ),
    );
  }

  /// Measure the bundled UI font, rather than assuming character counts. Keep
  /// the normal 11dp label unless a word/2-line layout actually needs a tiny
  /// adjustment. Never cancel a user's enlarged-text preference.
  TextStyle _labelStyle(String label, ColorScheme scheme, double width) {
    final scaler = MediaQuery.textScalerOf(context);
    final style = TextStyle(
        fontFamily: Theme.of(context).textTheme.bodyMedium?.fontFamily,
        fontSize: 11,
        height: 1.1,
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
        letterSpacing: 0);
    if (scaler.scale(11) > 12.1) return style;
    // Cell width 64 minus 4dp backplate padding and a 2dp glyph-fit allowance.
    final available = math.max(1.0, width - 6);
    final words = label.trim().split(RegExp(r'\s+'));
    for (final size in [11.0, 10.75, 10.5, 10.25, 10.0, 9.75]) {
      final candidate = style.copyWith(fontSize: size);
      final painter = TextPainter(
          text: TextSpan(text: label, style: candidate),
          textDirection: Directionality.of(context),
          textScaler: scaler,
          maxLines: 2,
          ellipsis: '…')
        ..layout(maxWidth: available);
      var fits = !painter.didExceedMaxLines;
      painter.dispose();
      for (final word in words) {
        final wordPainter = TextPainter(
            text: TextSpan(text: word, style: candidate),
            textDirection: Directionality.of(context),
            textScaler: scaler,
            maxLines: 1)
          ..layout();
        if (wordPainter.width > available) fits = false;
        wordPainter.dispose();
        if (!fits) break;
      }
      if (fits) return candidate;
    }
    return style.copyWith(fontSize: 9.75);
  }

  Widget _actionTile(DashboardAction action, ColorScheme scheme,
      {required double circle, required double width}) {
    final labelStyle = _labelStyle(action.label, scheme, width);
    return Semantics(
      button: true,
      label: action.label,
      excludeSemantics: true,
      onTap: () => _close(action),
      // The permanent below-icon label already describes this action.
      // Keep the semantics action, but do not show a redundant hover tooltip.
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('dashboard-action-${action.label}'),
          onTap: () => _close(action),
          borderRadius: BorderRadius.circular(12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
                width: circle,
                height: circle,
                decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: scheme.surface,
                    border: Border.all(color: scheme.outlineVariant),
                    boxShadow: [
                      BoxShadow(
                          color: scheme.shadow.withValues(alpha: .14),
                          blurRadius: 8,
                          offset: const Offset(0, 3))
                    ]),
                child:
                    EduFlowIcon(action.icon, size: 22, color: scheme.primary)),
            const SizedBox(height: 4),
            // A small neutral backplate keeps below-icon labels readable over
            // both light and dark dashboard data behind the blur.
            Flexible(
                child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 0),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 2, vertical: 1),
                    decoration: BoxDecoration(
                        color: scheme.surface,
                        borderRadius: BorderRadius.circular(5)),
                    child: Text(action.label,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: labelStyle))),
          ]),
        ),
      ),
    );
  }
}

class _FanArcPainter extends CustomPainter {
  final Offset center;
  final List<
          ({Rect rect, double radiusX, double radiusY, double angle, int band})>
      cells;
  final bool rtl;
  final double progress;
  final Color color;
  const _FanArcPainter(
      {required this.center,
      required this.cells,
      required this.rtl,
      required this.progress,
      required this.color});
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..color = color.withValues(alpha: .32 * progress);
    for (var band = 0; band < 3; band++) {
      final group = cells.where((c) => c.band == band).toList();
      if (group.length < 2) continue;
      final first = group.first.angle;
      final last = group.last.angle;
      final start = rtl ? -last : math.pi + first;
      canvas.drawArc(
          Rect.fromCenter(
              center: center,
              width: group.first.radiusX * 2 * progress,
              height: group.first.radiusY * 2 * progress),
          start,
          last - first,
          false,
          paint);
    }
  }

  @override
  bool shouldRepaint(covariant _FanArcPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.cells != cells ||
      oldDelegate.center != center ||
      oldDelegate.color != color;
}
