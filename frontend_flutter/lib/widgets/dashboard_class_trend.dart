import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/scheduler.dart' show TickerCanceled;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:intl/intl.dart' show DateFormat;
import '../core/api_service.dart';
import '../core/hierarchy_adapter.dart';
import '../core/friendly_error.dart';
import 'dashboard_chart_material.dart';
import 'eduflow_search_select.dart';

@immutable
class AttendanceTrendPoint {
  final DateTime date;
  final int present, absent, late;
  const AttendanceTrendPoint(this.date, this.present, this.absent, this.late);

  static List<AttendanceTrendPoint> parse(dynamic raw) {
    if (raw is! Map || raw['attendance'] is! Map) return [];
    final rows = (raw['attendance'] as Map)['recent_dates'];
    if (rows is! List) return [];
    final result = <DateTime, AttendanceTrendPoint>{};
    for (final record in rows.whereType<Map>()) {
      final date = DateTime.tryParse('${record['date'] ?? ''}');
      final present = HierarchyAdapter.asInt(record['present']);
      final absent = HierarchyAdapter.asInt(record['absent']);
      final late = HierarchyAdapter.asInt(record['late']);
      if (date == null ||
          present == null ||
          absent == null ||
          late == null ||
          present < 0 ||
          absent < 0 ||
          late < 0) continue;
      result[date] = AttendanceTrendPoint(date, present, absent, late);
    }
    return result.values.toList()..sort((a, b) => a.date.compareTo(b.date));
  }
}

/// The first available class is selected automatically; later choices use the existing class overview API. Caller
/// checks the existing staff privileges before constructing this widget.
/// Only the attendance recent_dates payload is retained; no inference of rates.
class DashboardClassTrend extends StatefulWidget {
  final List<dynamic> classes;
  const DashboardClassTrend({super.key, required this.classes});
  @override
  State<DashboardClassTrend> createState() => _DashboardClassTrendState();
}

class _DashboardClassTrendState extends State<DashboardClassTrend> {
  int? _classId;
  bool _loading = false, _fetching = false;
  String? _error, _refreshError;
  List<AttendanceTrendPoint> _points = [];
  int _selected = 0, _request = 0, _chartReplay = 0, _dataRevision = 0;
  bool? _tabActive;
  Timer? _refreshTimer;

  void _inspectChart(double x, double width, {bool replay = false}) {
    final w = math.max(1.0, width - 28);
    final pos = ((x - 14) / w).clamp(0.0, 1.0);
    final next = (pos * (_points.length - 1)).round();
    setState(() {
      _selected = next;
      if (replay) _chartReplay++;
    });
  }

  void _replayChart() => setState(() => _chartReplay++);

  Map<int, String> get _classes => <int, String>{
        for (final c in widget.classes.whereType<Map>())
          if ((HierarchyAdapter.asInt(c['id']) ?? 0) > 0)
            HierarchyAdapter.asInt(c['id'])!:
                '${c['name'] ?? 'Class'} ${c['section'] ?? ''}'.trim(),
      };

  @override
  void initState() {
    super.initState();
    _syncClass();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = TickerMode.of(context);
    if (!active) {
      _refreshTimer?.cancel();
    } else if (_tabActive == false) {
      _refreshTimer?.cancel();
      // Stagger this from the overview refresh and keep the selected class
      // and plotted records visible until the new response arrives.
      _refreshTimer = Timer(const Duration(milliseconds: 430), () {
        if (mounted && _tabActive == true && _classId != null && !_fetching) {
          unawaited(_load(_classId, quiet: true));
        }
      });
    }
    _tabActive = active;
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant DashboardClassTrend oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncClass();
  }

  void _syncClass() {
    final classes = _classes;
    final id =
        classes.containsKey(_classId) ? _classId : classes.keys.firstOrNull;
    if (id != _classId) _load(id);
  }

  Future<void> _load(int? id, {bool quiet = false}) async {
    final preserve = quiet && id != null && id == _classId;
    if (preserve && _fetching) return;
    final request = ++_request;
    setState(() {
      _classId = id;
      _fetching = id != null;
      _loading = id != null && !preserve;
      _error = null;
      _refreshError = null;
      if (!preserve) {
        _dataRevision++;
        _points = [];
        _selected = 0;
      }
    });
    if (id == null) return;
    try {
      final response = await ApiService().get('/classes/$id/overview');
      final points = AttendanceTrendPoint.parse(response);
      if (!mounted || request != _request) return;
      setState(() {
        _loading = false;
        _fetching = false;
        // Honor a date chosen even while this quiet response was in flight.
        final wasLatest = _selected >= _points.length - 1;
        final previousDate = _points.isEmpty
            ? null
            : _points[_selected.clamp(0, _points.length - 1)].date;
        _points = points;
        final sameDate = previousDate == null
            ? -1
            : points.indexWhere((p) => p.date == previousDate);
        _selected = preserve && !wasLatest && sameDate >= 0
            ? sameDate
            : math.max(0, points.length - 1);
      });
    } catch (e) {
      if (mounted && request == _request) {
        setState(() {
          _loading = false;
          _fetching = false;
          // An expired session must never retain its previous data.
          final expired = e is ApiException && e.statusCode == 401;
          if (preserve && !expired) {
            _refreshError = friendlyError(e);
          } else {
            _points = [];
            _selected = 0;
            _error = friendlyError(e);
          }
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final classes = _classes;
    final selected = _points.isEmpty
        ? null
        : _points[_selected.clamp(0, _points.length - 1)];
    final primary = cs.primary;
    final absent = dark ? const Color(0xFFF59A9A) : const Color(0xFFB45353);
    final late = dark ? const Color(0xFFE4B96C) : const Color(0xFF94601F);
    final day = DateFormat('MMM d');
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
        Text('Class attendance trend',
            style: Theme.of(context)
                .textTheme
                .titleMedium
                ?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text('Up to 10 recorded dates · marks, not distinct students',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: cs.onSurfaceVariant)),
        const SizedBox(height: 16),
        EduFlowSearchSelect<int>(
            initialValue: classes.containsKey(_classId) ? _classId : null,
            isExpanded: true,
            decoration: const InputDecoration(
                labelText: 'Choose class',
                prefixIcon: EduFlowIcon(Icons.school_outlined)),
            items: [
              for (final e in classes.entries)
                DropdownMenuItem(
                    value: e.key,
                    child: Text(e.value, overflow: TextOverflow.ellipsis))
            ],
            onChanged: classes.isEmpty
                ? null
                : (id) {
                    if (id != _classId) _load(id);
                  }),
        const SizedBox(height: 12),
        if (_refreshError != null) ...[
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('Refresh unavailable: $_refreshError',
                style: TextStyle(fontSize: 12, color: cs.error)),
            TextButton(
                onPressed: () => _load(_classId, quiet: true),
                child: const Text('Retry')),
          ]),
          const SizedBox(height: 8),
        ],
        if (_loading)
          const LinearProgressIndicator()
        else if (_error != null)
          Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text(_error!, style: TextStyle(color: cs.error)),
            TextButton(
                onPressed: () => _load(_classId), child: const Text('Retry')),
          ])
        else if (_points.isEmpty)
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Text(
                  _classId == null
                      ? 'No classes available yet.'
                      : 'No dated attendance marks are available for this class.',
                  style: TextStyle(color: cs.onSurfaceVariant)))
        else ...[
          Wrap(spacing: 14, runSpacing: 5, children: [
            _legend('Present', primary),
            _legend('Absent', absent),
            _legend('Late', late),
          ]),
          const SizedBox(height: 10),
          LayoutBuilder(builder: (context, c) {
            final reduce = MediaQuery.disableAnimationsOf(context) ||
                MediaQuery.accessibleNavigationOf(context);
            return Semantics(
              label: 'Attendance records by date',
              hint:
                  'Tap to replay the graph or use the date slider to inspect records',
              button: true,
              onTap: _replayChart,
              child: FocusableActionDetector(
                shortcuts: const <ShortcutActivator, Intent>{
                  SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
                  SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
                },
                actions: <Type, Action<Intent>>{
                  ActivateIntent: CallbackAction<ActivateIntent>(
                    onInvoke: (_) {
                      _replayChart();
                      return null;
                    },
                  ),
                },
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  excludeFromSemantics: true,
                  onTapUp: (d) => _inspectChart(d.localPosition.dx, c.maxWidth,
                      replay: true),
                  onHorizontalDragStart: (d) => _inspectChart(
                      d.localPosition.dx, c.maxWidth,
                      replay: true),
                  onHorizontalDragUpdate: (d) =>
                      _inspectChart(d.localPosition.dx, c.maxWidth),
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey((_dataRevision, _chartReplay, reduce)),
                    tween: Tween(begin: 0, end: 1),
                    duration: reduce
                        ? Duration.zero
                        : const Duration(milliseconds: 480),
                    curve: Curves.easeOutCubic,
                    builder: (context, v, _) => SizedBox(
                        height: 166,
                        width: c.maxWidth,
                        child: RepaintBoundary(
                            child: CustomPaint(
                                key: const ValueKey('attendance-trend-plot'),
                                painter: _TrendPainter(_points, primary, absent,
                                    late, cs.outlineVariant, v, _selected)))),
                  ),
                ),
              ),
            );
          }),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text(day.format(_points.first.date),
                style: Theme.of(context).textTheme.bodySmall),
            Text(day.format(_points.last.date),
                style: Theme.of(context).textTheme.bodySmall),
          ]),
          const SizedBox(height: 10),
          if (selected != null)
            Wrap(spacing: 12, runSpacing: 6, children: [
              Text(day.format(selected.date),
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              Text('${selected.present} present'),
              Text('${selected.absent} absent'),
              Text('${selected.late} late'),
            ]),
          if (_points.length > 1)
            _JellyDateSlider(
                key: ValueKey(
                    'attendance-date-range-$_dataRevision-${_points.map((p) => p.date.toIso8601String()).join(',')}'),
                selected: _selected,
                dates: _points
                    .map((point) => day.format(point.date))
                    .toList(growable: false),
                onChanged: (index) => setState(() => _selected = index)),
        ],
      ]),
    );
  }

  Widget _legend(String label, Color c) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 12))
      ]);
}

/// Native Slider retains keyboard, semantic increase/decrease, date label,
/// discrete selection, and gesture arbitration. Only its paint is elastic;
/// releasing never changes the date selected by the user.
class _JellyDateSlider extends StatefulWidget {
  final int selected;
  final List<String> dates;
  final ValueChanged<int> onChanged;

  const _JellyDateSlider({
    super.key,
    required this.selected,
    required this.dates,
    required this.onChanged,
  });

  @override
  State<_JellyDateSlider> createState() => _JellyDateSliderState();
}

class _JellyDateSliderState extends State<_JellyDateSlider>
    with SingleTickerProviderStateMixin {
  late final AnimationController _recoil;
  final FocusNode _focus = FocusNode(debugLabel: 'Attendance date selector');
  double _anchor = 0;
  bool _held = false;
  bool _reduce = false;
  bool _demoQueued = false;
  int _motionGeneration = 0;

  @override
  void initState() {
    super.initState();
    _recoil = AnimationController.unbounded(vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduce = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    if (_reduce) {
      _motionGeneration++;
      _held = false;
      _recoil.value = 0;
    }
    if (!_demoQueued) {
      _demoQueued = true;
      if (!_reduce)
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_reduce && !_held && _motionGeneration == 0) {
            _demonstrate();
          }
        });
    }
  }

  void _spring(double from) {
    _recoil.animateWith(SpringSimulation(
      const SpringDescription(mass: 1, stiffness: 280, damping: 18),
      from,
      0,
      -1,
      tolerance: const Tolerance(distance: .006, velocity: .04),
    ));
  }

  Future<void> _demonstrate() async {
    final generation = ++_motionGeneration;
    final selected = widget.selected / (widget.dates.length - 1);
    // A visual tether only: the genuine native thumb/date remains stationary.
    _anchor = selected >= .5
        ? math.max(0.0, selected - .42)
        : math.min(1.0, selected + .42);
    try {
      await _recoil
          .animateTo(1,
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic)
          .orCancel;
      if (mounted && generation == _motionGeneration && !_reduce && !_held) {
        _spring(1);
      }
    } on TickerCanceled {/* interaction, reduced motion, or disposal */}
  }

  @override
  void didUpdateWidget(covariant _JellyDateSlider oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_reduce && !_held && oldWidget.selected != widget.selected) {
      _motionGeneration++;
      // Keyboard/semantics/chart selection uses the same bidirectional tether.
      _anchor = oldWidget.selected / (widget.dates.length - 1);
      _recoil.value = 1;
      _spring(1);
    }
  }

  @override
  void dispose() {
    _recoil.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _start(double _) {
    _focus.requestFocus();
    if (_reduce) return;
    _motionGeneration++;
    // The previous selected date is the tether, not the newly snapped value
    // supplied by native Slider on tap/drag start.
    setState(() {
      _anchor = widget.selected / (widget.dates.length - 1);
      _held = true;
    });
    _recoil.value = 1;
  }

  void _release(double _) {
    if (_reduce || !_held) return;
    setState(() => _held = false);
    // Underdamped, short recoil: the translucent anchor passes the thumb
    // slightly then returns to zero. It is purely visual.
    _spring(1);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final max = widget.dates.length - 1;
    final selected = widget.selected.clamp(0, max);
    final theme = SliderTheme.of(context);
    return AnimatedBuilder(
      animation: _recoil,
      builder: (context, _) => SliderTheme(
        data: theme.copyWith(
          trackHeight: 5,
          activeTrackColor: cs.primary.withValues(alpha: .48),
          inactiveTrackColor: cs.onSurfaceVariant.withValues(alpha: .16),
          thumbColor: cs.primary,
          overlayColor: cs.primary.withValues(alpha: .12),
          thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
          overlayShape: const RoundSliderOverlayShape(overlayRadius: 22),
          tickMarkShape: const RoundSliderTickMarkShape(tickMarkRadius: 1.4),
          activeTickMarkColor: cs.surface,
          inactiveTickMarkColor: cs.onSurfaceVariant.withValues(alpha: .40),
          trackShape: _JellyDateTrack(
            anchorFraction: _anchor,
            recoil: _reduce ? 0 : (_held ? 1 : _recoil.value),
            accent: cs.primary,
            highlight: cs.surface,
          ),
        ),
        child: SizedBox(
          height: 48,
          child: Slider(
            key: const ValueKey('attendance-jelly-slider'),
            focusNode: _focus,
            value: selected.toDouble(),
            min: 0,
            max: max.toDouble(),
            divisions: max,
            label: widget.dates[selected],
            semanticFormatterCallback: (value) =>
                widget.dates[value.round().clamp(0, max)],
            onChangeStart: _start,
            onChangeEnd: _release,
            onChanged: (v) => widget.onChanged(v.round()),
          ),
        ),
      ),
    );
  }
}

class _JellyDateTrack extends SliderTrackShape with BaseSliderTrackShape {
  final double anchorFraction, recoil;
  final Color accent, highlight;
  const _JellyDateTrack({
    required this.anchorFraction,
    required this.recoil,
    required this.accent,
    required this.highlight,
  });

  @override
  bool get isRounded => true;

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isEnabled = false,
    bool isDiscrete = false,
    required TextDirection textDirection,
  }) {
    final canvas = context.canvas;
    final rect = getPreferredRect(
        parentBox: parentBox,
        offset: offset,
        sliderTheme: sliderTheme,
        isEnabled: isEnabled,
        isDiscrete: isDiscrete);
    if (rect.width <= 0 || rect.height <= 0) return;
    final cy = rect.center.dy;
    final thumb = thumbCenter.dx.clamp(rect.left, rect.right).toDouble();
    final rtl = textDirection == TextDirection.rtl;
    final active = sliderTheme.activeTrackColor ?? accent;
    final inactive =
        sliderTheme.inactiveTrackColor ?? accent.withValues(alpha: .15);
    canvas.drawRRect(
        RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2)),
        Paint()..color = inactive);
    final lead = rtl ? rect.right : rect.left;
    final activeRect = Rect.fromLTRB(
        math.min(lead, thumb), rect.top, math.max(lead, thumb), rect.bottom);
    if (activeRect.width > 0) {
      canvas.drawRRect(
          RRect.fromRectAndRadius(activeRect, Radius.circular(rect.height / 2)),
          Paint()..color = active);
    }

    // Map the anchor using the exact same native slider track rectangle,
    // including RTL. No pixel estimates or independent gesture detector.
    final strength = recoil.abs().clamp(0.0, 1.0).toDouble();
    if (!isEnabled || strength < .012) return;
    final initial =
        rect.left + rect.width * (rtl ? 1 - anchorFraction : anchorFraction);
    final tether = (thumb + (initial - thumb) * recoil)
        .clamp(rect.left, rect.right)
        .toDouble();
    final distance = (thumb - tether).abs();
    if (distance < .7) return;
    final direction = thumb >= tether ? 1.0 : -1.0;
    final anchorRadius = (4.2 + 1.5 * strength);
    final thumbRadius = (7.0 + 2.0 * strength);
    final waist = (3.2 - distance / math.max(1, rect.width) * 1.8)
        .clamp(1.2, 3.2)
        .toDouble();
    final mid = (tether + thumb) / 2;
    final shoulder = math.min(distance * .25, 23.0);
    final path = Path()
      ..moveTo(tether, cy - anchorRadius)
      ..cubicTo(tether + direction * shoulder, cy - anchorRadius,
          mid - direction * shoulder * .3, cy - waist, mid, cy - waist)
      ..cubicTo(
          mid + direction * shoulder * .3,
          cy - waist,
          thumb - direction * shoulder,
          cy - thumbRadius,
          thumb,
          cy - thumbRadius)
      ..quadraticBezierTo(
          thumb + direction * thumbRadius, cy, thumb, cy + thumbRadius)
      ..cubicTo(thumb - direction * shoulder, cy + thumbRadius,
          mid + direction * shoulder * .3, cy + waist, mid, cy + waist)
      ..cubicTo(
          mid - direction * shoulder * .3,
          cy + waist,
          tether + direction * shoulder,
          cy + anchorRadius,
          tether,
          cy + anchorRadius)
      ..quadraticBezierTo(
          tether - direction * anchorRadius, cy, tether, cy - anchorRadius)
      ..close();
    canvas.drawPath(
        path, Paint()..color = accent.withValues(alpha: .25 * strength));
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = accent.withValues(alpha: .46 * strength));
    // One fine transparent glint gives the stretched material a jelly edge.
    final glint = Path()
      ..moveTo(tether, cy - anchorRadius + 1.3)
      ..quadraticBezierTo(mid, cy - waist, thumb, cy - thumbRadius + 1.3);
    canvas.drawPath(
        glint,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .8
          ..strokeCap = StrokeCap.round
          ..color = highlight.withValues(alpha: .58 * strength));
  }
}

class _TrendPainter extends CustomPainter {
  final List<AttendanceTrendPoint> points;
  final Color primary, absent, late, grid;
  final double progress;
  final int selected;
  const _TrendPainter(this.points, this.primary, this.absent, this.late,
      this.grid, this.progress, this.selected);
  @override
  void paint(Canvas canvas, Size s) {
    if (points.isEmpty) return;
    final w = math.max(1.0, s.width - 28), h = math.max(1.0, s.height - 24);
    final maxVal = math.max(1,
        points.expand((p) => [p.present, p.absent, p.late]).reduce(math.max));
    const top = 12.0, left = 14.0;
    for (var i = 0; i < 4; i++) {
      final y = top + h * i / 3;
      canvas.drawLine(
          Offset(left, y),
          Offset(left + w, y),
          Paint()
            ..color = grid
            ..strokeWidth = .7);
    }
    Offset point(int i, int n) => Offset(
        left + (points.length == 1 ? w / 2 : w * i / (points.length - 1)),
        top + h - (h * n / maxVal) * progress);
    void series(Color color, int Function(AttendanceTrendPoint) p, bool fill) {
      final xy = [
        for (var i = 0; i < points.length; i++) point(i, p(points[i]))
      ];
      final path = Path()..moveTo(xy.first.dx, xy.first.dy);
      for (final o in xy.skip(1)) {
        path.lineTo(o.dx, o.dy);
      }
      if (fill) {
        final area = Path.from(path)
          ..lineTo(xy.last.dx, top + h)
          ..lineTo(xy.first.dx, top + h)
          ..close();
        canvas.drawPath(
            area,
            Paint()
              ..shader = LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    color.withValues(alpha: .24),
                    color.withValues(alpha: .035),
                  ]).createShader(Rect.fromLTWH(left, top, w, h)));
      }
      canvas.drawPath(
          path.shift(const Offset(0, .8)),
          Paint()
            ..color = DashboardChartMaterial.shade(color, .23)
            ..strokeWidth = 2.9
            ..strokeCap = StrokeCap.round
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round);
      canvas.drawPath(
          path,
          Paint()
            ..shader = LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [DashboardChartMaterial.light(color, .21), color])
                .createShader(Rect.fromLTWH(left, top, w, h))
            ..strokeWidth = 2
            ..strokeCap = StrokeCap.round
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round);
      for (var i = 0; i < xy.length; i++) {
        DashboardChartMaterial.point(
            canvas, xy[i], i == selected ? 4.5 : 2.8, color);
      }
    }

    series(primary, (p) => p.present, true);
    series(absent, (p) => p.absent, false);
    series(late, (p) => p.late, false);
  }

  @override
  bool shouldRepaint(_TrendPainter old) =>
      old.points != points ||
      old.primary != primary ||
      old.absent != absent ||
      old.late != late ||
      old.grid != grid ||
      old.progress != progress ||
      old.selected != selected;
}
