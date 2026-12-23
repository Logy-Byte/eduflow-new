import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/tier_theme.dart';

/// A navigable schematic of the configured product tiers, not a location map.
/// Detailed descriptions remain in the existing explorer and wing detail sheet.
class DashboardNetworkMap extends StatefulWidget {
  final TierLevel activeTier;
  final bool Function(TierLevel) canSelect;
  final ValueChanged<TierLevel> onTierSelected;
  final VoidCallback onDetails;
  final VoidCallback? onWings;
  const DashboardNetworkMap(
      {super.key,
      required this.activeTier,
      required this.canSelect,
      required this.onTierSelected,
      required this.onDetails,
      this.onWings});

  @override
  State<DashboardNetworkMap> createState() => _DashboardNetworkMapState();
}

class _DashboardNetworkMapState extends State<DashboardNetworkMap>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flow;
  bool _reduce = false, _ticker = true;
  @override
  void initState() {
    super.initState();
    _flow = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1450));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    _ticker = TickerMode.of(context);
    if (_reduce || !_ticker) {
      _flow.stop();
      _flow.value = 1;
    } else if (!_flow.isAnimating && !_flow.isCompleted) {
      _flow.forward();
    }
  }

  @override
  void didUpdateWidget(covariant DashboardNetworkMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.activeTier != oldWidget.activeTier) _play();
  }

  void _play() {
    if (_reduce || !_ticker) return;
    _flow.forward(from: 0);
  }

  void _select(TierLevel tier) {
    if (!widget.canSelect(tier)) return;
    _play();
    widget.onTierSelected(tier);
  }

  @override
  void dispose() {
    _flow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final disabled = _reduce || !_ticker;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: cs.surface,
          borderRadius: BorderRadius.circular(18),
          border: dark ? Border.all(color: cs.outlineVariant) : null,
          boxShadow: dark
              ? []
              : [
                  BoxShadow(
                      color: const Color(0xFF64748B).withValues(alpha: .08),
                      blurRadius: 18,
                      offset: const Offset(0, 5))
                ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
              child: Text('Campus network',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800))),
          IconButton(
              onPressed: () {
                _play();
                widget.onDetails();
              },
              tooltip: 'Network details',
              icon: EduFlowIcon(Icons.account_tree_outlined, color: cs.primary)),
        ]),
        Text('8 connected workspaces',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: cs.onSurfaceVariant)),
        const SizedBox(height: 4),
        Text('Workspace hierarchy · select an available node',
            style: Theme.of(context)
                .textTheme
                .labelSmall
                ?.copyWith(color: cs.onSurfaceVariant)),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, c) {
          final largeText = MediaQuery.textScalerOf(context).scale(14) > 19;
          final layout = _NetworkLayout(c.maxWidth,
              wide: c.maxWidth >= 680 && !largeText, largeText: largeText);
          return SizedBox(
            height: layout.height,
            width: c.maxWidth,
            child: Stack(children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _NetworkLines(
                      layout: layout,
                      color: cs.primary.withValues(alpha: dark ? .36 : .27),
                      highlight: cs.primary,
                      flow: _flow,
                      reduce: disabled,
                    ),
                  ),
                ),
              ),
              for (final tier in TierLevel.values)
                Positioned.fromRect(
                  rect: layout.nodes[tier]!,
                  child: _node(context, tier, disabled, largeText),
                ),
            ]),
          );
        }),
        if (widget.onWings != null)
          Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                  onPressed: () {
                    _play();
                    widget.onWings!();
                  },
                  icon: AnimatedBuilder(
                      animation: _flow,
                      child: const EduFlowIcon(Icons.apartment_outlined, size: 17),
                      builder: (context, child) => Transform.translate(
                          offset: Offset(
                              disabled
                                  ? 0
                                  : -2.5 * math.sin(math.pi * _flow.value),
                              0),
                          child: child)),
                  label: const Text('Explore wings'))),
      ]),
    );
  }

  Widget _node(
      BuildContext context, TierLevel tier, bool reduce, bool largeText) {
    final cs = Theme.of(context).colorScheme;
    final active = tier == widget.activeTier;
    final selectable = widget.canSelect(tier);
    final foreground = selectable ? cs.onSurface : cs.onSurfaceVariant;
    final node = Semantics(
      button: selectable,
      enabled: selectable,
      selected: active,
      label: '${tier.title}, workspace ${tier.number}',
      child: Tooltip(
        message: tier.subtitle,
        child: Padding(
          padding: EdgeInsets.zero,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: selectable ? () => _select(tier) : null,
              child: AnimatedContainer(
                duration:
                    reduce ? Duration.zero : const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                decoration: BoxDecoration(
                    color:
                        active ? cs.primaryContainer : cs.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: active
                            ? cs.primary.withValues(alpha: .55)
                            : cs.outlineVariant.withValues(alpha: .72))),
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      EduFlowIcon(tier.icon,
                          size: 22,
                          color: selectable ? cs.primary : cs.onSurfaceVariant),
                      const SizedBox(height: 5),
                      Flexible(
                          child: Text(tier.title,
                              textAlign: TextAlign.center,
                              maxLines: largeText ? 3 : 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  fontSize: largeText ? 11 : 12,
                                  fontWeight: FontWeight.w600,
                                  color: active
                                      ? cs.onPrimaryContainer
                                      : foreground))),
                    ]),
              ),
            ),
          ),
        ),
      ),
    );
    if (reduce) return node;
    return AnimatedBuilder(
        animation: _flow,
        child: node,
        builder: (context, child) {
          final start = _NetworkLayout.stageOf(tier) * .15;
          final progress = Curves.easeOutCubic
              .transform(((_flow.value - start) / .46).clamp(0.0, 1.0));
          // Small layout-independent scale/translation; hit testing follows the node.
          return Transform.translate(
              offset: Offset(0, 4 * (1 - progress)),
              child:
                  Transform.scale(scale: .965 + .035 * progress, child: child));
        });
  }
}

/// Pure layout: vertical tree on phones and horizontal workflow on desktops.
/// These are conceptual product groupings, not live connections or privileges.
class _NetworkLayout {
  final double width;
  final bool wide, largeText;
  final Map<TierLevel, Rect> nodes = {};
  late final double height;
  static const edges = <(TierLevel, TierLevel)>[
    (TierLevel.platform, TierLevel.organization),
    (TierLevel.organization, TierLevel.campusLeadership),
    (TierLevel.campusLeadership, TierLevel.faculty),
    (TierLevel.campusLeadership, TierLevel.classesTimetables),
    (TierLevel.campusLeadership, TierLevel.students),
    (TierLevel.faculty, TierLevel.staffOps),
    (TierLevel.students, TierLevel.studentServices),
  ];
  static int stageOf(TierLevel t) => switch (t) {
        TierLevel.platform => 0,
        TierLevel.organization => 1,
        TierLevel.campusLeadership => 2,
        TierLevel.faculty ||
        TierLevel.classesTimetables ||
        TierLevel.students =>
          3,
        TierLevel.staffOps || TierLevel.studentServices => 4,
      };

  _NetworkLayout(this.width, {required this.wide, required this.largeText}) {
    if (wide) {
      final cell = width / 5;
      final nodeW = math.min(164.0, cell - 18);
      const nodeH = 78.0, gap = 22.0;
      height = nodeH * 3 + gap * 2;
      Rect rect(int col, int row) => Rect.fromCenter(
          center: Offset(cell * (col + .5), nodeH / 2 + row * (nodeH + gap)),
          width: nodeW,
          height: nodeH);
      nodes[TierLevel.platform] = rect(0, 1);
      nodes[TierLevel.organization] = rect(1, 1);
      nodes[TierLevel.campusLeadership] = rect(2, 1);
      nodes[TierLevel.faculty] = rect(3, 0);
      nodes[TierLevel.classesTimetables] = rect(3, 1);
      nodes[TierLevel.students] = rect(3, 2);
      nodes[TierLevel.staffOps] = rect(4, 0);
      nodes[TierLevel.studentServices] = rect(4, 2);
    } else {
      final cell = width / 3;
      final nodeW = math.max(1.0, cell - 8);
      final rootW = math.min(178.0, width * .68);
      final nodeH = largeText ? 90.0 : 68.0;
      const gap = 23.0;
      height = nodeH * 5 + gap * 4;
      Rect rect(int col, int row, {bool root = false}) => Rect.fromCenter(
          center: Offset(root ? width / 2 : cell * (col + .5),
              nodeH / 2 + row * (nodeH + gap)),
          width: root ? rootW : nodeW,
          height: nodeH);
      nodes[TierLevel.platform] = rect(1, 0, root: true);
      nodes[TierLevel.organization] = rect(1, 1, root: true);
      nodes[TierLevel.campusLeadership] = rect(1, 2, root: true);
      nodes[TierLevel.faculty] = rect(0, 3);
      nodes[TierLevel.classesTimetables] = rect(1, 3);
      nodes[TierLevel.students] = rect(2, 3);
      nodes[TierLevel.staffOps] = rect(0, 4);
      nodes[TierLevel.studentServices] = rect(2, 4);
    }
  }

  Path edge(TierLevel from, TierLevel to) {
    final a = nodes[from]!, b = nodes[to]!;
    final start = wide ? a.centerRight : a.bottomCenter;
    final end = wide ? b.centerLeft : b.topCenter;
    if (wide) {
      final x = (start.dx + end.dx) / 2;
      return Path()
        ..moveTo(start.dx, start.dy)
        ..cubicTo(x, start.dy, x, end.dy, end.dx, end.dy);
    }
    final y = (start.dy + end.dy) / 2;
    return Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(start.dx, y, end.dx, y, end.dx, end.dy);
  }
}

class _NetworkLines extends CustomPainter {
  final _NetworkLayout layout;
  final Color color, highlight;
  final Animation<double> flow;
  final bool reduce;
  _NetworkLines(
      {required this.layout,
      required this.color,
      required this.highlight,
      required this.flow,
      required this.reduce})
      : super(repaint: reduce ? null : flow);
  @override
  void paint(Canvas canvas, Size s) {
    final base = Paint()
      ..color = color
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (final e in _NetworkLayout.edges) {
      final p = layout.edge(e.$1, e.$2);
      canvas.drawPath(p, base);
      final metric = p.computeMetrics().first;
      final tangent =
          metric.getTangentForOffset(math.max(0.0, metric.length - 2));
      if (tangent != null) {
        final v = tangent.vector, normal = Offset(-v.dy, v.dx);
        final tip = tangent.position;
        final arrow = Path()
          ..moveTo(tip.dx, tip.dy)
          ..lineTo((tip - v * 5 + normal * 3).dx, (tip - v * 5 + normal * 3).dy)
          ..moveTo(tip.dx, tip.dy)
          ..lineTo(
              (tip - v * 5 - normal * 3).dx, (tip - v * 5 - normal * 3).dy);
        canvas.drawPath(arrow, base);
      }
      // Finite trace from the parent to each child, staggered by graph depth.
      // No live activity indicator or network telemetry is implied.
      if (reduce || flow.value <= 0 || flow.value >= 1) continue;
      final start = _NetworkLayout.stageOf(e.$1) * .16;
      final progress = ((flow.value - start) / .40).clamp(0.0, 1.0);
      if (progress <= 0 || progress >= 1) continue;
      final end = metric.length * Curves.easeInOutCubic.transform(progress);
      final tail = math.max(0.0, end - math.min(32.0, metric.length * .65));
      final alpha = math.sin(math.pi * progress) * .88;
      final ink = Paint()
        ..color = highlight.withValues(alpha: alpha)
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawPath(metric.extractPath(tail, end), ink);
      final marker = metric.getTangentForOffset(end);
      if (marker != null)
        canvas.drawCircle(marker.position, 2.8,
            Paint()..color = highlight.withValues(alpha: alpha));
    }
  }

  @override
  bool shouldRepaint(covariant _NetworkLines old) =>
      old.layout.width != layout.width ||
      old.layout.height != layout.height ||
      old.layout.wide != layout.wide ||
      old.color != color ||
      old.highlight != highlight ||
      old.flow != flow ||
      old.reduce != reduce;
}
