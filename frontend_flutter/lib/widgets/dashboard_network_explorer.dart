import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';
import 'dashboard_network_map.dart';

enum _Section { details, wings }

/// Inline continuation of the approved network tree; no modal or new route.
class DashboardNetworkExplorer extends StatefulWidget {
  final TierLevel activeTier;
  final bool Function(TierLevel) canSelect;
  final ValueChanged<TierLevel> onTierSelected;
  final String? organizationName, institutionType;
  final int? classCount, facultyCount, studentCount, crossWingCount;
  final List<WingLeadershipSummary> wings;
  final AcademicWing? activeWing;
  final ValueChanged<AcademicWing> onWingSelected;
  final VoidCallback onInstitutionSelected;
  const DashboardNetworkExplorer({
    super.key,
    required this.activeTier,
    required this.canSelect,
    required this.onTierSelected,
    required this.wings,
    required this.onWingSelected,
    required this.onInstitutionSelected,
    this.organizationName,
    this.institutionType,
    this.classCount,
    this.facultyCount,
    this.studentCount,
    this.crossWingCount,
    this.activeWing,
  });
  @override
  State<DashboardNetworkExplorer> createState() =>
      _DashboardNetworkExplorerState();
}

class _DashboardNetworkExplorerState extends State<DashboardNetworkExplorer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flow;
  @override
  void initState() {
    super.initState();
    _flow = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 1450));
  }

  @override
  void dispose() {
    _flow.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reduce || !TickerMode.of(context)) {
      _flow.stop();
      _flow.value = 1;
    }
  }

  void _play() {
    if (_reduce || !TickerMode.of(context)) {
      _flow.stop();
      _flow.value = 1;
    } else {
      _flow.forward(from: 0);
    }
  }

  _Section? _section;
  final _panelHeader = GlobalKey();
  final _map = GlobalKey();
  bool get _reduce =>
      MediaQuery.disableAnimationsOf(context) ||
      MediaQuery.accessibleNavigationOf(context);

  void _scroll(GlobalKey key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final ctx = key.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(ctx,
            alignment: .08,
            duration:
                _reduce ? Duration.zero : const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic);
      }
    });
  }

  void _toggle(_Section section) {
    setState(() => _section = _section == section ? null : section);
    if (_section != null) {
      _play();
      _scroll(_panelHeader);
    } else {
      _flow.stop();
    }
  }

  void _close() {
    _flow.stop();
    setState(() => _section = null);
    _scroll(_map);
  }

  @override
  Widget build(BuildContext context) {
    final section = _section;
    final duration =
        _reduce ? Duration.zero : const Duration(milliseconds: 280);
    final panel = section == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _panel(context, section, duration),
          );
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      DashboardNetworkMap(
          key: _map,
          activeTier: widget.activeTier,
          canSelect: widget.canSelect,
          onTierSelected: widget.onTierSelected,
          onDetails: () => _toggle(_Section.details),
          onWings: widget.wings.isEmpty ? null : () => _toggle(_Section.wings)),
      if (_reduce)
        panel
      else
        AnimatedSize(
          duration: duration,
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: panel,
        ),
    ]);
  }

  Widget _panel(BuildContext context, _Section section, Duration duration) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final details = section == _Section.details;
    final name = widget.organizationName?.trim();
    final canWing = widget.canSelect(TierLevel.campusLeadership);
    final canOrg = widget.canSelect(TierLevel.organization);
    return Container(
        key: const ValueKey('network-inline-panel'),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: cs.surface,
            border: Border.all(color: cs.outlineVariant)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(key: _panelHeader, children: [
            Expanded(
                child: Text(details ? 'Network details' : 'Explore wings',
                    style: text.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w800))),
            IconButton(
                key: const ValueKey('network-inline-close'),
                tooltip: 'Close network panel',
                onPressed: _close,
                icon: const EduFlowIcon(Icons.close_rounded)),
          ]),
          Text(
              details
                  ? 'Workspace hierarchy · ' +
                      (name?.isNotEmpty == true
                          ? name!
                          : TierPalette.institutionCategoryTitle(
                              widget.institutionType))
                  : 'Academic wings · loaded campus records',
              style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 12),
          LayoutBuilder(builder: (context, bounds) {
            final wide = bounds.maxWidth >= 620 &&
                MediaQuery.textScalerOf(context).scale(14) <= 19;
            _ExplorerNode tier(TierLevel t,
                    [List<_ExplorerNode> children = const []]) =>
                _ExplorerNode(
                    key: ValueKey('network-detail-' + t.name),
                    icon: t.icon,
                    title: t.title,
                    subtitle: t.subtitle,
                    metrics: _tierMetrics(t),
                    selected: t == widget.activeTier,
                    children: children,
                    onTap: widget.canSelect(t)
                        ? () => widget.onTierSelected(t)
                        : null);
            final detailRoot = tier(TierLevel.platform, [
              tier(TierLevel.organization, [
                tier(TierLevel.campusLeadership, [
                  tier(TierLevel.faculty, [tier(TierLevel.staffOps)]),
                  tier(TierLevel.classesTimetables),
                  tier(TierLevel.students, [tier(TierLevel.studentServices)]),
                ]),
              ]),
            ]);
            final wingRoot = _ExplorerNode(
                key: const ValueKey('network-wing-root'),
                icon: Icons.corporate_fare_rounded,
                title: 'Campus wings',
                subtitle: 'Academic groupings',
                selected: true,
                children: [
                  for (final summary in widget.wings)
                    _ExplorerNode(
                        key: ValueKey('network-wing-' + summary.wing.name),
                        icon: summary.wing.icon,
                        title: summary.wing.label,
                        subtitle: summary.wing.gradeBand,
                        selected: widget.activeWing == summary.wing,
                        metrics: [
                          if (canWing) '${summary.classCount} classes',
                          if (widget.canSelect(TierLevel.students))
                            '${summary.studentCount} students',
                          if (widget.canSelect(TierLevel.faculty))
                            '${summary.facultyCount} faculty',
                          if (widget.canSelect(TierLevel.classesTimetables))
                            '${summary.slotCount} timetable slots',
                        ],
                        onTap: canWing
                            ? () => widget.onWingSelected(summary.wing)
                            : null),
                ]);
            final modelsRoot = _ExplorerNode(
                key: const ValueKey('network-model-root'),
                icon: Icons.account_balance_rounded,
                title: 'Supported institution models',
                subtitle: 'Institution categories',
                children: [
                  for (final model in TierPalette.institutionModels)
                    _ExplorerNode(
                        key: ValueKey('network-model-' + model.key),
                        icon: model.icon,
                        title: model.title,
                        subtitle: model.networkLabel,
                        onTap: canOrg ? widget.onInstitutionSelected : null),
                ]);
            Widget tree(_ExplorerNode node) => _ExplorerTree(
                node: node,
                wide: wide,
                flow: _flow,
                reduce: _reduce,
                depth: 0,
                cardBuilder: (node) => _branch(context,
                    key: node.key,
                    icon: node.icon,
                    title: node.title,
                    subtitle: node.subtitle,
                    metrics: node.metrics,
                    selected: node.selected,
                    onTap: node.onTap));
            return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  tree(details ? detailRoot : wingRoot),
                  if (!details) ...[
                    const SizedBox(height: 18),
                    tree(modelsRoot)
                  ],
                ]);
          }),
        ]));
  }

  List<String> _tierMetrics(TierLevel tier) {
    if (!widget.canSelect(tier)) return const [];
    switch (tier) {
      case TierLevel.organization:
        return [TierPalette.institutionCategoryTitle(widget.institutionType)];
      case TierLevel.campusLeadership:
        return [if (widget.classCount != null) '${widget.classCount} classes'];
      case TierLevel.faculty:
        return [
          if (widget.facultyCount != null) '${widget.facultyCount} faculty',
          if (widget.crossWingCount != null)
            '${widget.crossWingCount} cross-wing'
        ];
      case TierLevel.students:
        return [
          if (widget.studentCount != null) '${widget.studentCount} students'
        ];
      default:
        return const [];
    }
  }

  Widget _branch(
    BuildContext context, {
    required Key key,
    required IconData icon,
    required String title,
    required String subtitle,
    required List<String> metrics,
    required bool selected,
    VoidCallback? onTap,
  }) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final ink = selected || onTap != null ? cs.primary : cs.onSurfaceVariant;
    return Semantics(
      button: onTap != null,
      enabled: onTap != null,
      selected: selected,
      child: Material(
        color: selected ? cs.primaryContainer : cs.surfaceContainerLow,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
                color: selected
                    ? cs.primary.withValues(alpha: .55)
                    : cs.outlineVariant)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: key,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                      color: ink.withValues(alpha: .09),
                      borderRadius: BorderRadius.circular(9)),
                  child: EduFlowIcon(icon, size: 17, color: ink)),
              const SizedBox(width: 9),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(title,
                        style: text.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(subtitle,
                        style: text.bodySmall
                            ?.copyWith(color: cs.onSurfaceVariant)),
                    if (metrics.isNotEmpty) ...[
                      const SizedBox(height: 7),
                      Wrap(spacing: 4, runSpacing: 4, children: [
                        for (final metric in metrics)
                          Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 7, vertical: 4),
                              decoration: BoxDecoration(
                                  color: cs.primary.withValues(alpha: .07),
                                  borderRadius: BorderRadius.circular(7)),
                              child: Text(metric,
                                  style: text.labelSmall
                                      ?.copyWith(color: cs.onSurface))),
                      ]),
                    ],
                  ])),
              if (onTap != null)
                Padding(
                    padding: const EdgeInsets.only(left: 4, top: 6),
                    child: EduFlowIcon(Icons.arrow_forward_ios_rounded,
                        size: 12, color: ink)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _ExplorerNode {
  final Key key;
  final IconData icon;
  final String title, subtitle;
  final List<String> metrics;
  final bool selected;
  final VoidCallback? onTap;
  final List<_ExplorerNode> children;
  const _ExplorerNode(
      {required this.key,
      required this.icon,
      required this.title,
      required this.subtitle,
      this.metrics = const [],
      this.selected = false,
      this.onTap,
      this.children = const []});
}

/// Layout is intrinsic to the actual card content. On narrow screens, a real
/// shared branch spine and stems link nodes without clipping large text.
/// Wide cards branch into columns, with the same parent-to-child endpoints.
class _ExplorerTree extends StatelessWidget {
  final _ExplorerNode node;
  final bool wide, reduce;
  final Animation<double> flow;
  final int depth;
  final Widget Function(_ExplorerNode) cardBuilder;
  const _ExplorerTree(
      {required this.node,
      required this.wide,
      required this.reduce,
      required this.flow,
      required this.depth,
      required this.cardBuilder});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final children = node.children;
    Widget edge(_EdgeType type, {int branches = 1, bool last = false}) =>
        CustomPaint(
            key: ValueKey('explorer-edge-${node.key}-$type-$branches-$last'),
            painter: _ExplorerEdges(
                type: type,
                branches: branches,
                last: last,
                flow: flow,
                reduce: reduce,
                stage: depth,
                color: cs.primary.withValues(alpha: .30),
                highlight: cs.primary));
    Widget subtree(_ExplorerNode n, {bool? horizontal}) => _ExplorerTree(
        node: n,
        wide: horizontal ?? wide,
        reduce: reduce,
        flow: flow,
        depth: depth + 1,
        cardBuilder: cardBuilder);
    final horizontal = wide && children.length > 1 && children.length <= 4;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (wide)
        Align(
            alignment: Alignment.center,
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 380),
                child: cardBuilder(node)))
      else
        cardBuilder(node),
      if (children.length == 1) ...[
        SizedBox(height: 22, child: edge(_EdgeType.single)),
        subtree(children.single),
      ] else if (horizontal) ...[
        SizedBox(
            height: 25,
            child: edge(_EdgeType.split, branches: children.length)),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (var i = 0; i < children.length; i++)
            Expanded(
                child: Padding(
                    padding: EdgeInsets.only(
                        left: i == 0 ? 0 : 5,
                        right: i == children.length - 1 ? 0 : 5),
                    child: subtree(children[i], horizontal: false))),
        ]),
      ] else if (children.isNotEmpty) ...[
        SizedBox(height: 18, child: edge(_EdgeType.turn)),
        for (var i = 0; i < children.length; i++)
          Stack(children: [
            Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 25,
                child: edge(_EdgeType.rail, last: i == children.length - 1)),
            Padding(
                padding: EdgeInsets.only(
                    left: 25, bottom: i == children.length - 1 ? 0 : 10),
                child: subtree(children[i], horizontal: false)),
          ]),
      ],
    ]);
  }
}

enum _EdgeType { single, split, turn, rail }

class _ExplorerEdges extends CustomPainter {
  final _EdgeType type;
  final int branches, stage;
  final bool last, reduce;
  final Animation<double> flow;
  final Color color, highlight;
  _ExplorerEdges(
      {required this.type,
      required this.branches,
      required this.last,
      required this.stage,
      required this.flow,
      required this.reduce,
      required this.color,
      required this.highlight})
      : super(repaint: reduce ? null : flow);
  @override
  void paint(Canvas c, Size s) {
    if (s.isEmpty) return;
    final p = Paint()
      ..color = color
      ..strokeWidth = 1.7
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final paths = <Path>[];
    final cx = s.width / 2;
    switch (type) {
      case _EdgeType.single:
        paths.add(Path()
          ..moveTo(cx, 0)
          ..lineTo(cx, s.height));
      case _EdgeType.split:
        for (var i = 0; i < branches; i++) {
          final x = s.width * (i + .5) / branches;
          paths.add(Path()
            ..moveTo(cx, 0)
            ..cubicTo(cx, s.height * .48, x, s.height * .50, x, s.height));
        }
      case _EdgeType.turn:
        paths.add(Path()
          ..moveTo(cx, 0)
          ..lineTo(cx, 6)
          ..quadraticBezierTo(cx, 9, cx - 4, 9)
          ..lineTo(16, 9)
          ..quadraticBezierTo(12, 9, 12, 13)
          ..lineTo(12, s.height));
      case _EdgeType.rail:
        final y = math.min(27.0, s.height);
        paths.add(Path()
          ..moveTo(12, 0)
          ..lineTo(12, math.max(0, y - 4))
          ..quadraticBezierTo(12, y, 16, y)
          ..lineTo(s.width, y));
        if (!last) c.drawLine(Offset(12, y), Offset(12, s.height), p);
    }
    for (final path in paths) {
      c.drawPath(path, p);
      final metric = path.computeMetrics().first;
      final t = metric.getTangentForOffset(math.max(0.0, metric.length - 1));
      if (t != null && type != _EdgeType.turn) {
        final pos = t.position, v = t.vector, n = Offset(-v.dy, v.dx);
        c.drawLine(pos - v * 4 + n * 2.5, pos, p);
        c.drawLine(pos - v * 4 - n * 2.5, pos, p);
      }
      if (reduce || flow.value <= 0 || flow.value >= 1) continue;
      final normalized = ((flow.value - stage * .15) / .38).clamp(0.0, 1.0);
      if (normalized <= 0 || normalized >= 1) continue;
      final head = Curves.easeInOutCubic.transform(normalized) * metric.length;
      final tail = math.max(0.0, head - math.min(40.0, metric.length * .65));
      final alpha = math.sin(math.pi * normalized) * .9;
      c.drawPath(
          metric.extractPath(tail, head),
          Paint()
            ..color = highlight.withValues(alpha: alpha)
            ..strokeWidth = 2.8
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round);
      final marker = metric.getTangentForOffset(head);
      if (marker != null)
        c.drawCircle(marker.position, 2.5,
            Paint()..color = highlight.withValues(alpha: alpha));
    }
  }

  @override
  bool shouldRepaint(covariant _ExplorerEdges old) =>
      old.type != type ||
      old.branches != branches ||
      old.last != last ||
      old.stage != stage ||
      old.color != color ||
      old.highlight != highlight ||
      old.reduce != reduce ||
      old.flow != flow;
}
