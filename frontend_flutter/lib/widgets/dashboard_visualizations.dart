import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:eduflow_app/widgets/eduflow_date_picker.dart';
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';
import 'dashboard_scroll_reveal.dart';
import 'dashboard_chart_material.dart';
import 'attendance_month_calendar.dart';

/// Missing, invalid or out-of-range data is never painted as zero.
double? dashboardPercent(dynamic value) {
  final n = value is num
      ? value.toDouble()
      : double.tryParse(value?.toString() ?? '');
  return n != null && n.isFinite && n >= 0 && n <= 100 ? n : null;
}

@immutable
class EnrollmentBar {
  final String label;
  final int count;
  const EnrollmentBar(this.label, this.count);
}

/// A snapshot of linked student records, not historical trends or capacity.
List<EnrollmentBar> dashboardClassEnrollment(
    List<WingLeadershipSummary> wings, List<dynamic> students) {
  final classes = {
    for (final wing in wings)
      for (final c in wing.classes) c.id: c
  };
  final counts = <int, int>{};
  for (final student in students.whereType<Map>()) {
    final id = HierarchyAdapter.asInt(student['class_id']);
    if (id != null && classes.containsKey(id))
      counts.update(id, (v) => v + 1, ifAbsent: () => 1);
  }
  final ids = counts.keys.toList()
    ..sort((a, b) {
      final byName = classes[a]!.displayName.compareTo(classes[b]!.displayName);
      return byName != 0 ? byName : a.compareTo(b);
    });
  return [
    for (final id in ids) EnrollmentBar(classes[id]!.displayName, counts[id]!)
  ];
}

String _number(int value) => NumberFormat.decimalPattern().format(value);
String _percentage(double value) =>
    '${value.toStringAsFixed(value == value.roundToDouble() ? 0 : 1)}%';

class DashboardVisualizations extends StatelessWidget {
  final double? attendance;
  final double? collection;
  final String? rateLabel;
  final bool showFees;
  final bool studentScope;
  final bool showRates;
  final bool showDistribution;
  final DateTime? loadedAt;
  final List<WingLeadershipSummary> wings;
  final List<dynamic> students;
  final ValueChanged<AcademicWing>? onWingSelected;
  const DashboardVisualizations({
    super.key,
    this.attendance,
    this.collection,
    this.rateLabel,
    this.showFees = false,
    this.studentScope = false,
    this.showRates = true,
    this.showDistribution = true,
    this.loadedAt,
    this.wings = const [],
    this.students = const [],
    this.onWingSelected,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final enrollment = dashboardClassEnrollment(wings, students);
    final hasWings =
        students.isNotEmpty && wings.any((w) => w.studentCount > 0);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cs.surface,
        border: Border.all(color: cs.outlineVariant),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
                color: cs.primaryContainer,
                borderRadius: BorderRadius.circular(10)),
            child: EduFlowIcon(Icons.insights_rounded,
                size: 19, color: cs.onPrimaryContainer),
          ),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(
                    studentScope
                        ? 'Attendance insight'
                        : showRates
                            ? 'Campus analytics'
                            : 'Enrollment analytics',
                    style: Theme.of(context)
                        .textTheme
                        .titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700)),
                Text(
                    loadedAt == null
                        ? 'Current available snapshot'
                        : 'Loaded ${DateFormat.Hm().format(loadedAt!)} · available snapshot',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: cs.onSurfaceVariant)),
              ])),
        ]),
        const SizedBox(height: 14),
        if (showRates)
          LayoutBuilder(builder: (context, constraints) {
            final gauges = [
              _MetricGauge(
                  label: rateLabel ??
                      (studentScope ? 'Recorded rate' : 'Attendance today'),
                  value: attendance,
                  color: cs.primary),
              if (showFees)
                _MetricGauge(
                    label: 'Collected fees',
                    value: collection,
                    color: const Color(0xFF7694D9)),
            ];
            if (gauges.length == 1) return gauges.first;
            if (constraints.maxWidth < 218 ||
                MediaQuery.textScalerOf(context).scale(14) > 20) {
              return Column(children: [
                gauges.first,
                const SizedBox(height: 14),
                gauges.last
              ]);
            }
            return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: gauges.first),
              const SizedBox(width: 12),
              Expanded(child: gauges.last),
            ]);
          }),
        if (!studentScope && showDistribution) ...[
          if (showRates)
            const Padding(
                padding: EdgeInsets.symmetric(vertical: 16),
                child: Divider(height: 1)),
          Text('Students by wing',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('Loaded student records · select a wing to explore',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 12),
          if (hasWings)
            _WingBars(wings: wings, onSelected: onWingSelected)
          else
            _ChartEmpty(message: 'Wing student records are not available.'),
          const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Divider(height: 1)),
          Text('Class enrollment',
              style: Theme.of(context)
                  .textTheme
                  .titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text('Students linked to loaded classes · swipe to see more',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 12),
          if (enrollment.isNotEmpty)
            _EnrollmentBars(entries: enrollment)
          else
            _ChartEmpty(
                message: 'No linked class enrollment records available.'),
        ],
      ]),
    );
  }
}

class _MetricGauge extends StatelessWidget {
  final String label;
  final double? value;
  final Color color;
  const _MetricGauge(
      {required this.label, required this.value, required this.color});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final parsed = dashboardPercent(value);
    return Semantics(
      label:
          '$label: ${parsed == null ? 'Not available' : _percentage(parsed)}',
      child: Column(children: [
        SizedBox(
            width: 90,
            height: 90,
            child: Stack(alignment: Alignment.center, children: [
              Positioned.fill(
                  child: CustomPaint(
                      painter: _RingPainter(
                          value: parsed,
                          color: color,
                          track: cs.surfaceContainerHighest))),
              Padding(
                  padding: const EdgeInsets.all(15),
                  child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(parsed == null ? '—' : _percentage(parsed),
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(fontWeight: FontWeight.w800)))),
            ])),
        const SizedBox(height: 8),
        Text(label,
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .bodyMedium
                ?.copyWith(fontWeight: FontWeight.w600)),
        if (parsed == null)
          Text('Not available',
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: cs.onSurfaceVariant)),
      ]),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double? value;
  final Color color, track;
  const _RingPainter(
      {required this.value, required this.color, required this.track});
  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 9.0;
    final center = size.center(Offset.zero);
    final radius = (math.min(size.width, size.height) - stroke - 6) / 2;
    if (radius <= stroke) return;
    final rect = Rect.fromCircle(center: center, radius: radius);
    DashboardChartMaterial.arc(
        canvas, rect, -math.pi / 2, math.pi * 2, stroke, track,
        depth: 1, recessed: true);
    if ((value ?? 0) > 0) {
      DashboardChartMaterial.arc(canvas, rect, -math.pi / 2,
          math.pi * 2 * value! / 100, stroke, color);
    }
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) =>
      oldDelegate.value != value ||
      oldDelegate.color != color ||
      oldDelegate.track != track;
}

class _WingBars extends StatelessWidget {
  final List<WingLeadershipSummary> wings;
  final ValueChanged<AcademicWing>? onSelected;
  const _WingBars({required this.wings, this.onSelected});
  @override
  Widget build(BuildContext context) {
    final maxCount = wings.fold<int>(1, (v, w) => math.max(v, w.studentCount));
    final cs = Theme.of(context).colorScheme;
    return Column(children: [
      for (final wing in wings)
        Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: InkWell(
              onTap: onSelected == null ? null : () => onSelected!(wing.wing),
              borderRadius: BorderRadius.circular(8),
              child: Semantics(
                  label:
                      '${wing.wing.label}, ${wing.studentCount} loaded students',
                  button: onSelected != null,
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                  color: wing.wing.color,
                                  shape: BoxShape.circle)),
                          const SizedBox(width: 8),
                          Expanded(
                              child: Text(wing.wing.label,
                                  style:
                                      Theme.of(context).textTheme.bodySmall)),
                          Text(_number(wing.studentCount),
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium
                                  ?.copyWith(fontWeight: FontWeight.bold)),
                          if (onSelected != null)
                            EduFlowIcon(Icons.chevron_right,
                                size: 16, color: cs.onSurfaceVariant),
                        ]),
                        const SizedBox(height: 6),
                        LayoutBuilder(builder: (context, bounds) {
                          return Container(
                              height: 9,
                              decoration: DashboardChartMaterial.barDecoration(
                                  cs.surfaceContainerHighest,
                                  horizontal: true),
                              child: Align(
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Container(
                                      height: 9,
                                      width: bounds.maxWidth *
                                          wing.studentCount /
                                          maxCount,
                                      decoration:
                                          DashboardChartMaterial.barDecoration(
                                              wing.wing.color,
                                              horizontal: true))));
                        }),
                      ])),
            )),
    ]);
  }
}

class _EnrollmentBars extends StatefulWidget {
  final List<EnrollmentBar> entries;
  const _EnrollmentBars({required this.entries});
  @override
  State<_EnrollmentBars> createState() => _EnrollmentBarsState();
}

class _EnrollmentBarsState extends State<_EnrollmentBars> {
  final ScrollController _controller = ScrollController();
  bool _points = false;
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final maxCount =
        widget.entries.fold<int>(1, (v, e) => math.max(v, e.count));
    final labelHeight = MediaQuery.textScalerOf(context).scale(12) * 2.8;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 6, runSpacing: 4, children: [
        ChoiceChip(
            label: const Text('Bars'),
            selected: !_points,
            onSelected: (_) => setState(() => _points = false)),
        ChoiceChip(
            label: const Text('Points'),
            selected: _points,
            onSelected: (_) => setState(() => _points = true)),
      ]),
      const SizedBox(height: 8),
      Text(
          _points
              ? 'Point height shows enrollment'
              : 'Bar height shows enrollment',
          style: Theme.of(context)
              .textTheme
              .bodySmall
              ?.copyWith(color: cs.onSurfaceVariant)),
      const SizedBox(height: 8),
      LayoutBuilder(builder: (context, constraints) {
        final tileWidth = math.max(78.0,
            math.min(112.0, constraints.maxWidth / widget.entries.length));
        return Scrollbar(
          controller: _controller,
          thumbVisibility:
              tileWidth * widget.entries.length > constraints.maxWidth,
          child: SingleChildScrollView(
              controller: _controller,
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                for (final e in widget.entries)
                  SizedBox(
                      width: tileWidth,
                      child: Tooltip(
                          message: '${e.label}: ${e.count} students',
                          child: Semantics(
                              label: '${e.label}, ${e.count} loaded students',
                              child: Column(children: [
                                Text(_number(e.count),
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                            fontWeight: FontWeight.bold)),
                                const SizedBox(height: 5),
                                SizedBox(
                                    height: 108,
                                    child: Stack(
                                        alignment: Alignment.bottomCenter,
                                        children: [
                                          Container(
                                              height: 1,
                                              color: cs.outlineVariant),
                                          if (_points)
                                            Positioned(
                                                bottom: math.max(
                                                    0.0,
                                                    100 * e.count / maxCount -
                                                        5),
                                                child: Container(
                                                    width: 11,
                                                    height: 11,
                                                    decoration:
                                                        DashboardChartMaterial
                                                            .pointDecoration(
                                                                cs.primary)))
                                          else
                                            Container(
                                                width: 30,
                                                height:
                                                    100 * e.count / maxCount,
                                                decoration:
                                                    DashboardChartMaterial
                                                        .barDecoration(
                                                            cs.primary)),
                                        ])),
                                const SizedBox(height: 8),
                                SizedBox(
                                    height: labelHeight,
                                    child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 4),
                                        child: Text(e.label,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            textAlign: TextAlign.center,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                    color:
                                                        cs.onSurfaceVariant)))),
                              ])))),
              ])),
        );
      }),
    ]);
  }
}

class _ChartEmpty extends StatelessWidget {
  final String message;
  const _ChartEmpty({required this.message});
  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(10)),
        child: Text(message,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant)),
      );
}

/// Uses only the already-authorized snapshots passed by its caller.
class DashboardDataStudio extends StatefulWidget {
  final Map<dynamic, dynamic> kpis;
  final List<WingLeadershipSummary> wings;
  final List<dynamic> students,
      timetable,
      assignments,
      notices,
      exams,
      attendanceHistory,
      events;
  final bool showFees, studentScope;
  final double? attendance;
  final String? rateLabel;
  final ValueChanged<AcademicWing>? onWingSelected;
  final ValueChanged<int>? onNavigate;
  final DateTime? loadedAt, calendarMonth;
  final bool calendarLoading;
  final ValueChanged<DateTime>? onCalendarMonthChanged;
  const DashboardDataStudio(
      {super.key,
      this.kpis = const {},
      this.wings = const [],
      this.students = const [],
      this.timetable = const [],
      this.assignments = const [],
      this.notices = const [],
      this.exams = const [],
      this.attendanceHistory = const [],
      this.events = const [],
      this.showFees = false,
      this.studentScope = false,
      this.attendance,
      this.rateLabel,
      this.onWingSelected,
      this.onNavigate,
      this.loadedAt,
      this.calendarMonth,
      this.calendarLoading = false,
      this.onCalendarMonthChanged});
  @override
  State<DashboardDataStudio> createState() => _DashboardDataStudioState();
}

class _DashboardDataStudioState extends State<DashboardDataStudio> {
  late Map<int, Map<int, int>> weekly;
  late List<DashboardDatedEvent> dates;
  late List<EnrollmentBar> enrollment;
  late List<WingLeadershipSummary> distribution;
  bool get studentScope => widget.studentScope;
  bool get showFees => widget.showFees;
  Map<dynamic, dynamic> get kpis => widget.kpis;
  List<dynamic> get students => widget.students;
  List<dynamic> get attendanceHistory => widget.attendanceHistory;
  DateTime? get loadedAt => widget.loadedAt;
  DateTime? get calendarMonth => widget.calendarMonth;
  bool get calendarLoading => widget.calendarLoading;
  String? get rateLabel => widget.rateLabel;
  ValueChanged<AcademicWing>? get onWingSelected => widget.onWingSelected;
  ValueChanged<int>? get onNavigate => widget.onNavigate;
  ValueChanged<DateTime>? get onCalendarMonthChanged =>
      widget.onCalendarMonthChanged;

  @override
  void initState() {
    super.initState();
    _project(null);
  }

  @override
  void didUpdateWidget(covariant DashboardDataStudio oldWidget) {
    super.didUpdateWidget(oldWidget);
    _project(oldWidget);
  }

  void _project(DashboardDataStudio? old) {
    // Snapshots use replaced list instances. Theme, viewport and navigation
    // changes should not repeatedly sort/scan the entire loaded record set.
    if (old == null || !identical(old.timetable, widget.timetable)) {
      weekly = dashboardWeekActivity(widget.timetable);
    }
    if (old == null ||
        !identical(old.notices, widget.notices) ||
        !identical(old.exams, widget.exams) ||
        !identical(old.assignments, widget.assignments) ||
        !identical(old.events, widget.events)) {
      dates = dashboardDatedEvents(
          notices: widget.notices,
          exams: widget.exams,
          assignments: widget.assignments,
          scheduledEvents: widget.events);
    }
    if (old == null ||
        !identical(old.wings, widget.wings) ||
        !identical(old.students, widget.students)) {
      enrollment = dashboardClassEnrollment(widget.wings, widget.students);
      distribution = widget.wings.where((w) => w.studentCount > 0).toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final rate = studentScope
        ? widget.attendance
        : widget.attendance ??
            dashboardPercent(kpis['today_attendance_percent']);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(studentScope ? 'Learning insights' : 'Campus insights',
          style: Theme.of(context)
              .textTheme
              .titleLarge
              ?.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 4),
      Text(
          loadedAt == null
              ? 'Available records'
              : 'Snapshot loaded ${DateFormat.Hm().format(loadedAt!)}',
          style: Theme.of(context)
              .textTheme
              .bodySmall
              ?.copyWith(color: cs.onSurfaceVariant)),
      const SizedBox(height: 12),
      if (studentScope) ...[
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            TextButton.icon(
              onPressed: onNavigate == null ? null : () => onNavigate!(6),
              icon: const EduFlowIcon(Icons.auto_stories_outlined, size: 17),
              label: const Text('Active Homework'),
            ),
            TextButton.icon(
              onPressed: onNavigate == null ? null : () => onNavigate!(7),
              icon: const EduFlowIcon(Icons.event_available_outlined, size: 17),
              label: const Text('Upcoming Exams'),
            ),
            TextButton.icon(
              onPressed: onNavigate == null ? null : () => onNavigate!(4),
              icon: const EduFlowIcon(Icons.schedule_outlined, size: 17),
              label: const Text('Lectures Today'),
            ),
          ],
        ),
        const SizedBox(height: 8),
      ],
      LayoutBuilder(builder: (context, c) {
        final cards = <Widget>[
          _StudioPanel(
              title: 'Attendance',
              subtitle: rateLabel ??
                  (studentScope
                      ? 'Recorded rate'
                      : 'Today · available campus rate'),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _StudioGauge(
                        value: dashboardPercent(rate),
                        color: cs.primary,
                        half: true),
                    TextButton(
                        onPressed:
                            onNavigate == null ? null : () => onNavigate!(5),
                        child: const Text('View attendance')),
                  ])),
          if (!studentScope && showFees)
            _StudioPanel(
                title: 'Fee Collection',
                subtitle: 'Recorded share collected',
                child: _FeeProgress(kpis: kpis, onNavigate: onNavigate)),
          if (!studentScope)
            _StudioPanel(
                title: 'Student distribution',
                subtitle: 'Share of loaded students by academic wing',
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (students.isEmpty || distribution.isEmpty)
                        const _ChartEmpty(
                            message: 'Wing student records unavailable.')
                      else
                        _WingDistribution(
                            wings: distribution, onSelected: onWingSelected),
                      const SizedBox(height: 12),
                      const Divider(height: 1),
                      const SizedBox(height: 12),
                      Wrap(spacing: 16, runSpacing: 8, children: [
                        for (final metric in [
                          ('Total Students', 'total_students', 1),
                          ('Faculty & Staff', 'total_teachers', 2),
                          ('Classes & Sections', 'total_classes', 3),
                        ])
                          InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: onNavigate == null
                                  ? null
                                  : () => onNavigate!(metric.$3),
                              child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                      vertical: 5, horizontal: 2),
                                  child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(kpis[metric.$2]?.toString() ?? '—',
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium
                                                ?.copyWith(
                                                    fontWeight:
                                                        FontWeight.w800)),
                                        Text(metric.$1,
                                            style: Theme.of(context)
                                                .textTheme
                                                .labelSmall
                                                ?.copyWith(
                                                    color:
                                                        cs.onSurfaceVariant)),
                                      ]))),
                      ]),
                    ])),
          _StudioPanel(
              title: 'Scheduled lessons',
              subtitle: 'Weekly timetable · loaded slot counts, not attendance',
              child: _WeekHeatmap(
                  weekly: weekly,
                  onTap: onNavigate == null ? null : () => onNavigate!(4))),
          if (!studentScope)
            _StudioPanel(
                title: 'Class enrollment',
                subtitle: 'Students linked to loaded classes · actual counts',
                child: enrollment.isEmpty
                    ? const _ChartEmpty(
                        message: 'No linked enrollment records available.')
                    : _CombinedEnrollment(entries: enrollment)),
          if (studentScope)
            _StudioPanel(
                title: 'Recorded attendance',
                subtitle: rateLabel == null
                    ? 'Dated attendance records · blank days are unknown'
                    : 'Records: $rateLabel · blank days are unknown',
                child: _AttendanceCalendar(records: attendanceHistory)),
          _StudioPanel(
              title: 'Calendar timeline',
              subtitle:
                  'Loaded activity by day · not complete attendance history',
              child: _DatedActivityCalendar(
                  events: dates,
                  initialMonth: calendarMonth,
                  onNavigate: onNavigate,
                  loading: calendarLoading,
                  onMonthChanged: onCalendarMonthChanged)),
        ];
        Widget reveal(Widget card) => DashboardScrollReveal(child: card);
        Widget stack(List<Widget> items) =>
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) const SizedBox(height: 12),
                reveal(items[i])
              ]
            ]);
        Widget pair(Widget left, Widget right) =>
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: left),
              const SizedBox(width: 12),
              Expanded(child: right)
            ]);
        if (c.maxWidth < 570) return stack(cards);
        if (studentScope)
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                pair(stack([cards[0], cards[1]]), reveal(cards[2])),
                const SizedBox(height: 12),
                reveal(cards.last)
              ]);
        if (showFees)
          return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                pair(reveal(cards[0]), reveal(cards[1])),
                const SizedBox(height: 12),
                pair(reveal(cards[2]), stack([cards[3], cards[4]])),
                const SizedBox(height: 12),
                reveal(cards.last)
              ]);
        return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              pair(stack([cards[0], cards[2]]), stack([cards[1], cards[3]])),
              const SizedBox(height: 12),
              reveal(cards.last)
            ]);
      }),
    ]);
  }
}

class _StudioPanel extends StatelessWidget {
  final String title, subtitle;
  final Widget child;
  const _StudioPanel(
      {required this.title, required this.subtitle, required this.child});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
        decoration: BoxDecoration(
            color: cs.surface,
            border: Theme.of(context).brightness == Brightness.dark
                ? Border.all(color: cs.outlineVariant)
                : null,
            boxShadow: Theme.of(context).brightness == Brightness.light
                ? [
                    BoxShadow(
                        color: const Color(0xFF64748B).withValues(alpha: .09),
                        blurRadius: 16,
                        offset: const Offset(0, 4))
                  ]
                : [],
            borderRadius: BorderRadius.circular(16)),
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(subtitle,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 14),
          child,
        ]));
  }
}

/// Runs once when the chart actually reaches the viewport; never loops.
class _ChartEntrance extends StatefulWidget {
  final Duration duration;
  final Widget Function(BuildContext, double) builder;
  final bool replayOnTap;
  final String label;
  const _ChartEntrance(
      {super.key,
      required this.duration,
      required this.builder,
      this.replayOnTap = true,
      this.label = 'Replay chart animation'});
  @override
  State<_ChartEntrance> createState() => _ChartEntranceState();
}

class _ChartEntranceState extends State<_ChartEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: widget.duration);
  ScrollableState? _scrollable;
  ScrollPosition? _position;
  bool _queued = false, _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context) ||
        !TickerMode.of(context)) {
      _started = true;
      _controller.value = 1;
    }
    final scrollable = Scrollable.maybeOf(context);
    final position = scrollable?.position;
    if (_position != position) {
      _position?.removeListener(_schedule);
      _scrollable = scrollable;
      _position = position;
      if (!_started) _position?.addListener(_schedule);
    }
    _schedule();
  }

  void _schedule() {
    if (_queued || _started || !mounted) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      if (!mounted || _started) return;
      final render = context.findRenderObject();
      final viewport = _scrollable?.context.findRenderObject();
      if (render is RenderBox && render.hasSize) {
        final rect = render.localToGlobal(Offset.zero) & render.size;
        final view = viewport is RenderBox && viewport.hasSize
            ? viewport.localToGlobal(Offset.zero) & viewport.size
            : Offset.zero & MediaQuery.sizeOf(context);
        if (rect.overlaps(view.inflate(12))) {
          _started = true;
          final scrolling = _position?.isScrollingNotifier.value ?? false;
          _position?.removeListener(_schedule);
          _position = null;
          if (scrolling) {
            _controller.value = 1;
          } else {
            _controller.forward();
          }
        }
      }
    });
  }

  @override
  void dispose() {
    _position?.removeListener(_schedule);
    _controller.dispose();
    super.dispose();
  }

  void replay() {
    _started = true;
    _position?.removeListener(_schedule);
    if (MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context) ||
        !TickerMode.of(context)) {
      _controller.value = 1;
    } else {
      _controller.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final chart = RepaintBoundary(
        child: AnimatedBuilder(
            animation: _controller,
            builder: (context, _) =>
                widget.builder(context, _controller.value)));
    if (!widget.replayOnTap) return chart;
    return FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
            replay();
            return null;
          })
        },
        child: Semantics(
            onTap: replay,
            hint: widget.label,
            child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: replay,
                excludeFromSemantics: true,
                child: chart)));
  }
}

class _StudioGauge extends StatelessWidget {
  final double? value;
  final Color color;
  final bool half;
  const _StudioGauge(
      {required this.value, required this.color, this.half = false});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      label: value == null
          ? 'Attendance rate not available'
          : 'Attendance rate ${_percentage(value!)}',
      child: Center(
          child: Column(children: [
        SizedBox(
            width: 188,
            height: 108,
            child: _ChartEntrance(
              key: ValueKey('attendance-${value ?? 'unknown'}'),
              duration: const Duration(milliseconds: 700),
              builder: (_, progress) => CustomPaint(
                  key: const ValueKey('attendance-speedometer'),
                  painter: _StudioArcPainter(
                      value == null
                          ? null
                          : value! * Curves.easeOutCubic.transform(progress),
                      color,
                      cs.surfaceContainerHighest,
                      cs.onSurface)),
            )),
        Text(value == null ? '—' : _percentage(value!),
            style: Theme.of(context)
                .textTheme
                .headlineMedium
                ?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(value == null ? 'Not available' : '0 – 100%',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: cs.onSurfaceVariant)),
      ])),
    );
  }
}

class _StudioArcPainter extends CustomPainter {
  final double? value;
  final Color color, track, ink;
  const _StudioArcPainter(this.value, this.color, this.track, this.ink);
  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 12.0;
    final radius =
        math.min(size.width / 2 - stroke - 2, size.height - stroke - 10);
    if (radius <= 12) return;
    final center = Offset(size.width / 2, size.height - 11);
    final rect = Rect.fromCircle(center: center, radius: radius);
    // Machined, recessed bezel and rounded color arc. The active sweep is
    // unchanged, so the needle and the display show the same exact rate.
    DashboardChartMaterial.arc(canvas, rect, math.pi, math.pi, stroke, track,
        depth: 2, recessed: true);
    if (value != null && value! > 0) {
      DashboardChartMaterial.arc(
          canvas, rect, math.pi, math.pi * value! / 100, stroke, color,
          depth: 2.5);
    }
    // Major/minor ticks are evenly spaced over 0..100, never color-coded thresholds.
    for (var i = 0; i <= 10; i++) {
      final a = math.pi + math.pi * i / 10;
      final dir = Offset(math.cos(a), math.sin(a));
      canvas.drawLine(
          center + dir * (radius - 11),
          center + dir * (radius - (i % 5 == 0 ? 19 : 15)),
          Paint()
            ..strokeWidth = i % 5 == 0 ? 1.7 : 1
            ..strokeCap = StrokeCap.round
            ..color = ink.withValues(alpha: .52));
    }
    if (value != null) {
      final a = math.pi + math.pi * value! / 100;
      final dir = Offset(math.cos(a), math.sin(a));
      final perpendicular = Offset(-dir.dy, dir.dx);
      final tip = center + dir * (radius - 22);
      final needle = Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo((center + perpendicular * 2.8).dx,
            (center + perpendicular * 2.8).dy)
        ..lineTo((center - perpendicular * 2.8).dx,
            (center - perpendicular * 2.8).dy)
        ..close();
      canvas.drawPath(needle.shift(const Offset(0, 1.1)),
          Paint()..color = Colors.black.withValues(alpha: .2));
      canvas.drawPath(
          needle,
          Paint()
            ..shader = LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  DashboardChartMaterial.light(ink, .34),
                  ink,
                ]).createShader(needle.getBounds().inflate(1)));
      DashboardChartMaterial.point(canvas, center, 6, color);
      DashboardChartMaterial.point(canvas, center, 2.5, ink);
    }
  }

  @override
  bool shouldRepaint(covariant _StudioArcPainter old) =>
      old.value != value ||
      old.color != color ||
      old.track != track ||
      old.ink != ink;
}

const _studioPalette = <Color>[
  Color(0xFF2563EB),
  Color(0xFF0D9488),
  Color(0xFFE5A33D),
  Color(0xFF64748B),
];

class _WingDistribution extends StatelessWidget {
  final List<WingLeadershipSummary> wings;
  final ValueChanged<AcademicWing>? onSelected;
  const _WingDistribution({required this.wings, this.onSelected});
  @override
  Widget build(BuildContext context) {
    final total = wings.fold<int>(0, (n, w) => n + w.studentCount);
    final cs = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Center(
          child: SizedBox(
              width: 174,
              height: 174,
              child: _ChartEntrance(
                key: ValueKey(
                    'wing-distribution-${wings.map((w) => w.studentCount).join(',')}'),
                duration: Duration(milliseconds: 320 + 210 * wings.length),
                builder: (context, progress) => CustomPaint(
                    key: const ValueKey('student-distribution-pie'),
                    painter: _DistributionPie(
                        wings.map((w) => w.studentCount).toList(),
                        cs.surface,
                        cs.outlineVariant,
                        progress)),
              ))),
      const SizedBox(height: 8),
      Text(_number(total),
          textAlign: TextAlign.center,
          style: Theme.of(context)
              .textTheme
              .headlineSmall
              ?.copyWith(fontWeight: FontWeight.w800)),
      Text('Students in loaded wings',
          textAlign: TextAlign.center,
          style: Theme.of(context)
              .textTheme
              .bodySmall
              ?.copyWith(color: cs.onSurfaceVariant)),
      const SizedBox(height: 12),
      for (var i = 0; i < wings.length; i++)
        InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onSelected == null ? null : () => onSelected!(wings[i].wing),
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(children: [
                  Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                          color: _studioPalette[i % _studioPalette.length],
                          borderRadius: BorderRadius.circular(3))),
                  const SizedBox(width: 8),
                  Expanded(child: Text(wings[i].wing.label)),
                  Text(
                      '${_number(wings[i].studentCount)} · ${(100 * wings[i].studentCount / total).toStringAsFixed(0)}%',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (onSelected != null)
                    const EduFlowIcon(Icons.chevron_right, size: 16),
                ]))),
    ]);
  }
}

class _DistributionPie extends CustomPainter {
  final List<int> counts;
  final Color separator, outline;
  final double progress;
  const _DistributionPie(
      this.counts, this.separator, this.outline, this.progress);
  @override
  void paint(Canvas canvas, Size size) {
    final total = counts.fold<int>(0, (a, b) => a + b);
    if (total <= 0) return;
    // Retain the circular, proportional face (no perspective distortion of
    // the quantities). The small dark extrusion below it sits behind the face.
    final radius = math.min(size.width, size.height) / 2 - 10;
    if (radius <= 0) return;
    final center = size.center(Offset.zero) - const Offset(0, 3);
    final rect = Rect.fromCircle(center: center, radius: radius);
    final totalPhases = 1.0 + counts.length;
    final phase = progress * totalPhases;
    canvas.drawArc(
        rect,
        -math.pi / 2,
        2 * math.pi * phase.clamp(0.0, 1.0),
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..color = outline);
    final wedges = <(Rect, double, double, Color)>[];
    var start = -math.pi / 2;
    for (var i = 0; i < counts.length; i++) {
      final sweep = 2 * math.pi * counts[i] / total;
      final t = (phase - 1 - i).clamp(0.0, 1.0);
      if (t > 0 && sweep > 0) {
        final reveal = Curves.easeOutCubic.transform((t / .78).clamp(0.0, 1.0));
        final pop = 1 + .035 * math.sin(math.pi * t);
        final face = Rect.fromCircle(center: center, radius: radius * pop);
        wedges.add((
          face,
          start,
          sweep * reveal,
          _studioPalette[i % _studioPalette.length]
        ));
      }
      start += sweep;
    }
    for (final (face, from, sweep, color) in wedges) {
      canvas.drawArc(face.shift(const Offset(0, 6)), from, sweep, true,
          Paint()..color = DashboardChartMaterial.shade(color, .46));
    }
    for (final (face, from, sweep, color) in wedges) {
      final surface = Paint()
        ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              DashboardChartMaterial.light(color, .34),
              color,
              DashboardChartMaterial.shade(color, .17),
            ],
            stops: const [
              0,
              .46,
              1
            ]).createShader(face);
      canvas.drawArc(face, from, sweep, true, surface);
      // A fine highlight just within the arc gives the edge a rounded bevel.
      canvas.drawArc(
          face.deflate(1.4),
          from,
          sweep,
          false,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6
            ..color = DashboardChartMaterial.light(color, .36));
      if (counts.length > 1) {
        canvas.drawLine(
            center,
            center + Offset(math.cos(from), math.sin(from)) * face.width / 2,
            Paint()
              ..color = separator
              ..strokeWidth = 1.5);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DistributionPie old) =>
      old.progress != progress ||
      old.separator != separator ||
      old.outline != outline ||
      old.counts.join(',') != counts.join(',');
}

class _FeeProgress extends StatelessWidget {
  final Map<dynamic, dynamic> kpis;
  final ValueChanged<int>? onNavigate;
  const _FeeProgress({required this.kpis, this.onNavigate});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final rate = dashboardPercent(kpis['fee_collection_percent']);
    final currency = kpis['currency'] ?? '';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(rate == null ? '—' : _percentage(rate),
            style: Theme.of(context)
                .textTheme
                .headlineMedium
                ?.copyWith(fontWeight: FontWeight.w800)),
        Text(rate == null ? 'Collection rate unavailable' : 'Collected',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: cs.onSurfaceVariant)),
        const SizedBox(height: 12),
        Center(
            child: SizedBox(
          width: 160,
          height: 188,
          child: _ChartEntrance(
            key: ValueKey('fee-liquid-${rate ?? 'unknown'}'),
            duration: const Duration(milliseconds: 850),
            replayOnTap: false,
            builder: (context, progress) =>
                _FeeJar(rate: rate, progress: progress),
          ),
        )),
      ]),
      const SizedBox(height: 14),
      for (final entry in [
        ('Billed', 'total_billed'),
        ('Collected', 'total_collected')
      ])
        if (kpis[entry.$2] != null)
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                Expanded(
                    child: Text(entry.$1,
                        style: TextStyle(color: cs.onSurfaceVariant))),
                Flexible(
                    child: Text('$currency ${kpis[entry.$2]}',
                        textAlign: TextAlign.end,
                        style: const TextStyle(fontWeight: FontWeight.w700))),
              ])),
      TextButton(
          onPressed: onNavigate == null ? null : () => onNavigate!(8),
          child: const Text('View fees')),
    ]);
  }
}

/// A bounded, viewport-aware glass jar. Water moves around the exact mean
/// fill line; textual totals and percentage never depend on the animation.
class _FeeJar extends StatefulWidget {
  final double? rate;
  final double progress;
  const _FeeJar({required this.rate, required this.progress});
  @override
  State<_FeeJar> createState() => _FeeJarState();
}

class _FeeJarState extends State<_FeeJar> with TickerProviderStateMixin {
  late final _wave = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 1500));
  late final _ripple = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 760));
  Timer? _rest, _activationTimer;
  bool? _wasTabActive;
  bool _activationHold = false;
  ScrollPosition? _position;
  ScrollableState? _scrollable;
  bool _visible = false, _queued = false, _reduced = false;
  Offset? _origin;
  @override
  void initState() {
    super.initState();
    _wave.addStatusListener((status) {
      if (status == AnimationStatus.completed && _visible && !_reduced) {
        _rest?.cancel();
        // A brief quiet interval allows low-power and test frame loops to settle.
        _rest = Timer(const Duration(milliseconds: 240), () {
          if (mounted && _visible && !_reduced) _wave.forward(from: 0);
        });
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tabActive = TickerMode.of(context);
    if (!tabActive) {
      _activationTimer?.cancel();
      _activationHold = false;
    } else if (_wasTabActive == false) {
      // The navigation pill owns the first transition frames. Keep the
      // already-painted jar still until that animation has settled.
      _activationHold = true;
      _activationTimer?.cancel();
      _activationTimer = Timer(const Duration(milliseconds: 320), () {
        _activationHold = false;
        if (mounted) {
          _schedule();
          WidgetsBinding.instance.ensureVisualUpdate();
        }
      });
    }
    _wasTabActive = tabActive;
    _reduced = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context) ||
        !tabActive ||
        ModalRoute.isCurrentOf(context) == false;
    _scrollable = Scrollable.maybeOf(context);
    final position = _scrollable?.position;
    if (_position != position) {
      _position?.removeListener(_schedule);
      _position?.isScrollingNotifier.removeListener(_schedule);
      _position = position;
      _position?.addListener(_schedule);
      _position?.isScrollingNotifier.addListener(_schedule);
    }
    _schedule();
  }

  @override
  void didUpdateWidget(covariant _FeeJar old) {
    super.didUpdateWidget(old);
    if (old.rate != widget.rate) _schedule();
  }

  void _schedule() {
    if (_queued || !mounted) return;
    _queued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _queued = false;
      if (!mounted) return;
      final render = context.findRenderObject();
      final viewport = _scrollable?.context.findRenderObject();
      final view = viewport is RenderBox && viewport.hasSize
          ? viewport.localToGlobal(Offset.zero) & viewport.size
          : Offset.zero & MediaQuery.sizeOf(context);
      final visible = !_reduced &&
          !_activationHold &&
          (_position?.isScrollingNotifier.value != true) &&
          widget.rate != null &&
          widget.rate! > 0 &&
          render is RenderBox &&
          render.hasSize &&
          (render.localToGlobal(Offset.zero) & render.size).overlaps(view);
      if (!visible) {
        _visible = false;
        _rest?.cancel();
        _wave.stop();
        _ripple.stop();
        return;
      }
      if (!_visible) {
        _visible = true;
        _wave.forward(from: 0);
      }
    });
  }

  void _disturb(Offset point) {
    if (_reduced || !_visible || widget.rate == null) return;
    // Hover movement is throttled; tap always replays from its actual position.
    _origin = point;
    _ripple.forward(from: 0);
  }

  void _disturbCenter() {
    final box = context.findRenderObject();
    if (box is RenderBox && box.hasSize) _disturb(box.size.center(Offset.zero));
  }

  @override
  void dispose() {
    _rest?.cancel();
    _activationTimer?.cancel();
    _position?.removeListener(_schedule);
    _position?.isScrollingNotifier.removeListener(_schedule);
    _wave.dispose();
    _ripple.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final interactive = widget.rate != null && widget.rate! > 0;
    return FocusableActionDetector(
        enabled: interactive,
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) {
            _disturbCenter();
            return null;
          })
        },
        child: Semantics(
          label: widget.rate == null
              ? 'Collection rate unavailable'
              : 'Collected ${_percentage(widget.rate!)}',
          onTap: interactive ? _disturbCenter : null,
          hint: interactive ? 'Tap the liquid to make a ripple' : null,
          child: MouseRegion(
            cursor: interactive
                ? SystemMouseCursors.click
                : SystemMouseCursors.basic,
            onEnter: (e) => _disturb(e.localPosition),
            onHover: (e) {
              if (!_ripple.isAnimating || _ripple.value > .34)
                _disturb(e.localPosition);
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTapDown: (e) => _disturb(e.localPosition),
              child: RepaintBoundary(
                  child: AnimatedBuilder(
                animation: Listenable.merge([_wave, _ripple]),
                builder: (_, __) => CustomPaint(
                  key: const ValueKey('fee-liquid-progress'),
                  painter: _LiquidFeePainter(
                    rate: widget.rate,
                    progress: widget.progress,
                    accent: cs.primary,
                    track: cs.surfaceContainerHighest,
                    edge: cs.outlineVariant,
                    ink: cs.onSurfaceVariant,
                    wave: _reduced ? 0 : _wave.value,
                    ripple: _reduced ? 1 : _ripple.value,
                    origin: _origin,
                  ),
                ),
              )),
            ),
          ),
        ));
  }
}

class _LiquidFeePainter extends CustomPainter {
  final double? rate;
  final double progress, wave, ripple;
  final Color accent, track, edge, ink;
  final Offset? origin;
  const _LiquidFeePainter(
      {required this.rate,
      required this.progress,
      required this.accent,
      required this.track,
      required this.edge,
      required this.ink,
      required this.wave,
      required this.ripple,
      this.origin});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Rect.fromLTRB(22, 8, size.width - 22, size.height - 8);
    final shell = RRect.fromRectAndRadius(rect, const Radius.circular(25));
    final inside = rect.deflate(5);
    final innerShell =
        RRect.fromRectAndRadius(inside, const Radius.circular(20));
    // Inset depth and a lightweight glass reflection. No blurred mask or
    // offscreen compositing during the liquid's ambient wave animation.
    canvas.drawRRect(shell.shift(const Offset(0, 2.5)),
        Paint()..color = Colors.black.withValues(alpha: .10));
    canvas.drawRRect(
        shell,
        Paint()
          ..shader =
              DashboardChartMaterial.cylindrical(track).createShader(rect));
    final fraction =
        (rate ?? 0) / 100 * Curves.easeOutCubic.transform(progress);
    final mean = inside.bottom - inside.height * fraction;
    canvas.save();
    canvas.clipRRect(innerShell);
    if (fraction > 0) {
      final amplitude = math.min(
          3.0,
          math.min(inside.height * fraction, inside.height * (1 - fraction)) *
              .4);
      final energy = math.sin(math.pi * wave).abs();
      // A small fixed sample count is smooth at this chart's actual size.
      // Mean correction preserves the exact fill volume through each ripple.
      const samples = 36;
      final heights = List<double>.filled(samples + 1, 0);
      final movingRipple = origin != null && ripple < 1;
      var average = 0.0;
      for (var i = 0; i <= samples; i++) {
        final x = inside.left + inside.width * i / samples;
        final ambient = amplitude *
            energy *
            math.sin(i / samples * math.pi * 4 - wave * math.pi * 4);
        final distance = movingRipple ? (x - origin!.dx).abs() : 0.0;
        final impulse = movingRipple
            ? amplitude *
                2.2 *
                (1 - ripple) *
                math.exp(-distance / 37) *
                math.sin(distance / 7 - ripple * math.pi * 6)
            : 0.0;
        heights[i] = ambient + impulse;
        average += heights[i];
      }
      average /= heights.length;
      final surface = Path()
        ..moveTo(inside.left, mean + heights.first - average);
      for (var i = 1; i <= samples; i++) {
        surface.lineTo(inside.left + inside.width * i / samples,
            mean + heights[i] - average);
      }
      final water = Path.from(surface)
        ..lineTo(inside.right, inside.bottom)
        ..lineTo(inside.left, inside.bottom)
        ..close();
      canvas.drawPath(
          water,
          Paint()
            ..shader = DashboardChartMaterial.cylindrical(accent)
                .createShader(inside));
      // A shaded thin band just below the mean line adds internal volume.
      // Always clipped within the existing fill, including 0% / 100% bounds.
      canvas.save();
      canvas.clipPath(water);
      canvas.drawRect(
          Rect.fromLTRB(inside.left, mean, inside.right, inside.bottom),
          Paint()
            ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.white.withValues(alpha: .16),
                  Colors.transparent,
                  Colors.black.withValues(alpha: .15),
                ],
                stops: const [
                  0,
                  .33,
                  1
                ]).createShader(inside));
      if (movingRipple) {
        canvas.drawCircle(
            origin!,
            8 + ripple * 55,
            Paint()
              ..color = Colors.white.withValues(alpha: .32 * (1 - ripple))
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.6);
      }
      canvas.restore();
      canvas.drawPath(
          surface,
          Paint()
            ..color = Colors.white.withValues(alpha: .69)
            ..strokeWidth = 1.6
            ..style = PaintingStyle.stroke);
    }
    canvas.restore();
    // Side reflections, rim and measurement marks create a glass container.
    canvas.drawRRect(
        shell,
        Paint()
          ..color = edge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4);
    canvas.drawRRect(
        innerShell,
        Paint()
          ..color = Colors.white.withValues(alpha: .27)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1);
    // Two small specular highlights read as curved glass rather than an
    // opaque flat rectangle. They're bounded by the original jar silhouette.
    canvas.drawLine(
        Offset(rect.left + 11, rect.top + 26),
        Offset(rect.left + 11, rect.bottom - 26),
        Paint()
          ..color = Colors.white.withValues(alpha: .45)
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round);
    final rim =
        Rect.fromLTWH(rect.left + 10, rect.top + 3, rect.width - 20, 10);
    canvas.drawOval(
        rim,
        Paint()
          ..color = Colors.white.withValues(alpha: .35)
          ..strokeWidth = 1.1
          ..style = PaintingStyle.stroke);
    canvas.drawLine(
        Offset(rect.right - 8, rect.top + 30),
        Offset(rect.right - 8, rect.bottom - 30),
        Paint()
          ..color = Colors.white.withValues(alpha: .20)
          ..strokeWidth = 1.2
          ..strokeCap = StrokeCap.round);
    for (var i = 0; i <= 4; i++) {
      final y = inside.bottom - inside.height * i / 4;
      canvas.drawLine(
          Offset(rect.right + 3, y),
          Offset(rect.right + (i.isEven ? 10 : 7), y),
          Paint()
            ..color = ink
            ..strokeWidth = 1.2);
    }
    void label(String value, double y) {
      final painter = TextPainter(
          text: TextSpan(
              text: value,
              style: TextStyle(
                  color: ink, fontSize: 9, fontWeight: FontWeight.w700)),
          textDirection: TextDirection.ltr)
        ..layout();
      painter.paint(canvas, Offset(0, y - painter.height / 2));
    }

    label('100%', inside.top);
    label('0%', inside.bottom);
  }

  @override
  bool shouldRepaint(covariant _LiquidFeePainter old) =>
      old.rate != rate ||
      old.progress != progress ||
      old.accent != accent ||
      old.track != track ||
      old.edge != edge ||
      old.ink != ink ||
      old.wave != wave ||
      old.ripple != ripple ||
      old.origin != origin;
}

class _CombinedEnrollment extends StatelessWidget {
  final List<EnrollmentBar> entries;
  const _CombinedEnrollment({required this.entries});
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final maxCount = entries.fold<int>(1, (a, e) => math.max(a, e.count));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 12, runSpacing: 6, children: [
        Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 11, height: 11, color: cs.primary.withValues(alpha: .55)),
          const SizedBox(width: 5),
          const Text('Enrollment bars')
        ]),
        Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 9,
              height: 9,
              decoration:
                  BoxDecoration(color: cs.primary, shape: BoxShape.circle)),
          const SizedBox(width: 5),
          const Text('Class points')
        ]),
      ]),
      const SizedBox(height: 12),
      LayoutBuilder(builder: (context, c) {
        final cell = math.max(68.0, c.maxWidth / entries.length);
        final labelHeight = MediaQuery.textScalerOf(context).scale(12) * 2.8;
        if (entries.length > 24) {
          final countHeight = MediaQuery.textScalerOf(context).scale(14) * 1.5;
          return SizedBox(
            key: const ValueKey('large-class-enrollment-chart'),
            height: countHeight + 8 + 128 + 8 + labelHeight,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemExtent: cell,
              itemCount: entries.length,
              itemBuilder: (context, index) {
                final e = entries[index];
                return Tooltip(
                  message: '${e.label}: ${e.count} students',
                  child: Column(children: [
                    SizedBox(
                        height: countHeight,
                        child: Text(_number(e.count),
                            textAlign: TextAlign.center,
                            style:
                                const TextStyle(fontWeight: FontWeight.w700))),
                    const SizedBox(height: 8),
                    CustomPaint(
                        size: Size(cell, 128),
                        painter: _EnrollmentCellPainter(
                            count: e.count,
                            previous:
                                index == 0 ? null : entries[index - 1].count,
                            next: index + 1 == entries.length
                                ? null
                                : entries[index + 1].count,
                            maxCount: maxCount,
                            color: cs.primary,
                            grid: cs.outlineVariant)),
                    const SizedBox(height: 8),
                    SizedBox(
                        height: labelHeight,
                        child: Text(e.label,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.labelSmall))
                  ]),
                );
              },
            ),
          );
        }
        return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
                width: cell * entries.length,
                child: Column(children: [
                  Row(children: [
                    for (final e in entries)
                      SizedBox(
                          width: cell,
                          child: Text(_number(e.count),
                              textAlign: TextAlign.center,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)))
                  ]),
                  const SizedBox(height: 8),
                  _ChartEntrance(
                      duration: const Duration(milliseconds: 650),
                      builder: (context, v) => CustomPaint(
                          key: const ValueKey('class-enrollment-chart'),
                          size: Size(cell * entries.length, 128),
                          painter: _CombinedEnrollmentPainter(
                              entries,
                              maxCount,
                              cell,
                              cs.primary,
                              cs.outlineVariant,
                              Curves.easeOutCubic.transform(v)))),
                  const SizedBox(height: 8),
                  Row(children: [
                    for (final e in entries)
                      SizedBox(
                          width: cell,
                          height: labelHeight,
                          child: Tooltip(
                              message: '${e.label}: ${e.count} students',
                              child: Text(e.label,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style:
                                      Theme.of(context).textTheme.labelSmall)))
                  ]),
                ])));
      }),
      const SizedBox(height: 4),
      Text('Bars and points show the same student count per class.',
          style: Theme.of(context)
              .textTheme
              .labelSmall
              ?.copyWith(color: cs.onSurfaceVariant)),
    ]);
  }
}

/// Each visible large-series cell draws its own bar and half of the two
/// adjacent segments. The complete chart remains scrollable, but allocating
/// one potentially 10,000px picture plus thousands of text widgets is avoided.
class _EnrollmentCellPainter extends CustomPainter {
  final int count, maxCount;
  final int? previous, next;
  final Color color, grid;
  const _EnrollmentCellPainter(
      {required this.count,
      required this.previous,
      required this.next,
      required this.maxCount,
      required this.color,
      required this.grid});
  @override
  void paint(Canvas canvas, Size size) {
    final bottom = size.height - 7, height = bottom - 8, x = size.width / 2;
    double y(int value) => bottom - height * value / maxCount;
    for (var i = 0; i <= 4; i++) {
      final dy = bottom - height * i / 4;
      canvas.drawLine(
          Offset(0, dy),
          Offset(size.width, dy),
          Paint()
            ..color = grid
            ..strokeWidth = .8);
    }
    final center = Offset(x, y(count));
    DashboardChartMaterial.bar(
        canvas,
        Rect.fromLTRB(x - 15, center.dy, x + 15, bottom),
        Color.lerp(color, Colors.white, .12)!);
    final paint = Paint()
      ..color = DashboardChartMaterial.shade(color, .16)
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    if (previous != null)
      canvas.drawLine(Offset(0, (y(previous!) + center.dy) / 2), center, paint);
    if (next != null)
      canvas.drawLine(
          center, Offset(size.width, (y(next!) + center.dy) / 2), paint);
    DashboardChartMaterial.point(canvas, center, 4.6, color);
  }

  @override
  bool shouldRepaint(covariant _EnrollmentCellPainter old) =>
      old.count != count ||
      old.previous != previous ||
      old.next != next ||
      old.maxCount != maxCount ||
      old.color != color ||
      old.grid != grid;
}

class _CombinedEnrollmentPainter extends CustomPainter {
  final List<EnrollmentBar> entries;
  final int maxCount;
  final double cell, progress;
  final Color color, grid;
  const _CombinedEnrollmentPainter(this.entries, this.maxCount, this.cell,
      this.color, this.grid, this.progress);
  @override
  void paint(Canvas canvas, Size size) {
    final bottom = size.height - 7, h = bottom - 8;
    for (var i = 0; i <= 4; i++) {
      final y = bottom - h * i / 4;
      canvas.drawLine(
          Offset(0, y),
          Offset(size.width, y),
          Paint()
            ..color = grid
            ..strokeWidth = .8);
    }
    final path = Path();
    final points = <Offset>[];
    for (var i = 0; i < entries.length; i++) {
      final x = cell * (i + .5),
          y = bottom - h * entries[i].count / maxCount * progress;
      final bar = Rect.fromLTRB(x - 15, y, x + 15, bottom);
      DashboardChartMaterial.bar(
          canvas, bar, Color.lerp(color, Colors.white, .12)!);
      points.add(Offset(x, y));
      if (i == 0)
        path.moveTo(x, y);
      else
        path.lineTo(x, y);
    }
    // Dark, thin underside and glossy face give the line depth without
    // changing its data coordinates or using a second series.
    canvas.drawPath(
        path.shift(const Offset(0, .9)),
        Paint()
          ..color = DashboardChartMaterial.shade(color, .36)
          ..strokeWidth = 2.6
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke);
    canvas.drawPath(
        path,
        Paint()
          ..color = DashboardChartMaterial.shade(color, .16)
          ..strokeWidth = 1.8
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round
          ..style = PaintingStyle.stroke);
    for (final point in points) {
      DashboardChartMaterial.point(canvas, point, 4.6, color);
    }
  }

  @override
  bool shouldRepaint(covariant _CombinedEnrollmentPainter old) =>
      old.entries != entries ||
      old.progress != progress ||
      old.color != color ||
      old.grid != grid ||
      old.cell != cell;
}

/// Counts actual weekdays and periods, never synthetic past activity.
Map<int, Map<int, int>> dashboardWeekActivity(List<dynamic> slots) {
  final result = <int, Map<int, int>>{};
  for (final slot in slots.whereType<Map>()) {
    final day = HierarchyAdapter.asInt(slot['day_of_week']);
    final period = HierarchyAdapter.asInt(slot['period_number']);
    if (day == null ||
        day < 0 ||
        day > 6 ||
        period == null ||
        period < 1 ||
        period > 24) continue;
    result
        .putIfAbsent(day, () => {})
        .update(period, (count) => count + 1, ifAbsent: () => 1);
  }
  return result;
}

class _WeekHeatmap extends StatelessWidget {
  final Map<int, Map<int, int>> weekly;
  final VoidCallback? onTap;
  const _WeekHeatmap({required this.weekly, this.onTap});
  @override
  Widget build(BuildContext context) {
    if (weekly.isEmpty)
      return const _ChartEmpty(
          message: 'No timetable slots with weekday and period available.');
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final cs = Theme.of(context).colorScheme;
    final availablePeriods = weekly.values.expand((m) => m.keys).toList()
      ..sort();
    final periods = List.generate(
        availablePeriods.last - availablePeriods.first + 1,
        (i) => availablePeriods.first + i);
    final peak = weekly.values
        .expand((m) => m.values)
        .fold<int>(1, (a, b) => math.max(a, b));
    final total =
        weekly.values.expand((m) => m.values).fold<int>(0, (a, b) => a + b);
    final n = weekly.containsKey(6) ? 7 : 6;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
            child: Text('$total scheduled slots',
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800))),
        if (onTap != null)
          IconButton(
              tooltip: 'Open timetable',
              onPressed: onTap,
              icon: const EduFlowIcon(Icons.arrow_outward_rounded, size: 18))
      ]),
      _ChartEntrance(
          duration: const Duration(milliseconds: 520),
          builder: (context, progress) => SingleChildScrollView(
              key: const ValueKey('scheduled-heatmap'),
              scrollDirection: Axis.horizontal,
              child: Column(children: [
                Row(children: [
                  const SizedBox(width: 34),
                  for (var d = 0; d < n; d++)
                    SizedBox(
                        width: 33,
                        child: Text(days[d],
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.labelSmall))
                ]),
                const SizedBox(height: 5),
                for (final p in periods)
                  Row(children: [
                    SizedBox(
                        width: 34,
                        child: Text('P$p',
                            style: Theme.of(context).textTheme.labelSmall)),
                    for (var day = 0; day < n; day++)
                      SizedBox(
                          width: 33,
                          height: 32,
                          child: Padding(
                              padding: const EdgeInsets.all(3),
                              child: Tooltip(
                                  message:
                                      '${days[day]}, period $p: ${weekly[day]?[p] ?? 0} slots',
                                  child: Semantics(
                                      label:
                                          '${days[day]}, period $p: ${weekly[day]?[p] ?? 0} slots',
                                      child: Builder(builder: (context) {
                                        final count = weekly[day]?[p] ?? 0;
                                        final shade = count == 0
                                            ? cs.surfaceContainerHighest
                                            : Color.lerp(
                                                const Color(0xFF416AA1),
                                                const Color(0xFF153D78),
                                                count / peak)!;
                                        final paintColor = Color.lerp(
                                            cs.surfaceContainerHighest,
                                            shade,
                                            progress)!;
                                        return Container(
                                          alignment: Alignment.center,
                                          decoration: BoxDecoration(
                                              color: paintColor,
                                              gradient: DashboardChartMaterial
                                                  .tileLighting(paintColor,
                                                      empty: count == 0),
                                              borderRadius:
                                                  BorderRadius.circular(5)),
                                          child: count > 0
                                              ? Text('$count',
                                                  style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 10,
                                                      fontWeight:
                                                          FontWeight.bold))
                                              : null,
                                        );
                                      }))))),
                  ]),
              ]))),
      const SizedBox(height: 8),
      Text('Darker squares = more scheduled slots',
          style: Theme.of(context)
              .textTheme
              .labelSmall
              ?.copyWith(color: cs.onSurfaceVariant)),
    ]);
  }
}

@immutable
class DashboardDatedEvent {
  final DateTime date;
  final String title, kind;
  final int destination;
  const DashboardDatedEvent(this.date, this.title, this.kind, this.destination);
}

List<DashboardDatedEvent> dashboardDatedEvents(
    {List<dynamic> notices = const [],
    List<dynamic> exams = const [],
    List<dynamic> assignments = const [],
    List<dynamic> scheduledEvents = const []}) {
  final events = <DashboardDatedEvent>[];
  void collect(List<dynamic> records, String dateKey, String titleKey,
      String kind, int destination) {
    for (final record in records.whereType<Map>()) {
      final date = DateTime.tryParse(record[dateKey]?.toString() ?? '');
      final title = record[titleKey]?.toString().trim() ?? '';
      if (date != null && title.isNotEmpty)
        events.add(DashboardDatedEvent(date, title, kind, destination));
    }
  }

  collect(notices, 'created_at', 'title', 'Notice', 10);
  collect(exams, 'start_date', 'name', 'Exam', 7);
  collect(assignments, 'due_date', 'title', 'Assignment due', 6);
  collect(scheduledEvents, 'start_date', 'title', 'Event', 19);
  events.sort((a, b) => a.date.compareTo(b.date));
  return events;
}

class _DatedTimeline extends StatelessWidget {
  final List<DashboardDatedEvent> events;
  final ValueChanged<int>? onNavigate;
  const _DatedTimeline({required this.events, this.onNavigate});
  @override
  Widget build(BuildContext context) {
    if (events.isEmpty)
      return const _ChartEmpty(
          message: 'No dated items in the loaded records.');
    final cs = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      for (final event in events.take(6))
        InkWell(
            onTap: onNavigate == null
                ? null
                : () => onNavigate!(event.destination),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 9),
                child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                          width: 8,
                          height: 8,
                          margin: const EdgeInsets.only(top: 6),
                          decoration: BoxDecoration(
                              color: cs.primary, shape: BoxShape.circle)),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(
                                '${DateFormat('d MMM y').format(event.date)} · ${event.kind}',
                                style: Theme.of(context)
                                    .textTheme
                                    .labelSmall
                                    ?.copyWith(color: cs.onSurfaceVariant)),
                            const SizedBox(height: 2),
                            Text(event.title,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodyMedium
                                    ?.copyWith(fontWeight: FontWeight.w600)),
                          ])),
                      if (onNavigate != null)
                        EduFlowIcon(Icons.chevron_right,
                            size: 16, color: cs.onSurfaceVariant),
                    ]))),
      if (events.length > 6)
        Text('Showing first 6 of ${events.length} dated records',
            style: Theme.of(context)
                .textTheme
                .labelSmall
                ?.copyWith(color: cs.onSurfaceVariant)),
    ]);
  }
}

/// A day retains all recorded statuses; conflicting multi-period entries are
/// not arbitrarily relabeled as a whole-day present or absent.
Map<DateTime, Set<String>> dashboardAttendanceCalendar(List<dynamic> records) {
  final days = <DateTime, Set<String>>{};
  for (final r in records.whereType<Map>()) {
    final parsed = DateTime.tryParse(r['date']?.toString() ?? '');
    final status = r['status']?.toString().trim().toLowerCase() ?? '';
    if (parsed == null || status.isEmpty) continue;
    final day = DateTime(parsed.year, parsed.month, parsed.day);
    days.putIfAbsent(day, () => {}).add(status);
  }
  return days;
}

class _AttendanceCalendar extends StatelessWidget {
  final List<dynamic> records;
  const _AttendanceCalendar({required this.records});
  @override
  Widget build(BuildContext context) => AttendanceMonthCalendar(
        records: records
            .whereType<Map>()
            .map((r) => Map<String, dynamic>.from(r))
            .toList(),
      );
}

/// GitHub-like intensity cells derived only from dates actually present in the
/// loaded notice/exam/assignment/event records, with a readable selected-day detail.
class _DatedActivityCalendar extends StatefulWidget {
  final List<DashboardDatedEvent> events;
  final DateTime? initialMonth;
  final bool loading;
  final ValueChanged<DateTime>? onMonthChanged;
  final ValueChanged<int>? onNavigate;
  const _DatedActivityCalendar(
      {required this.events,
      this.initialMonth,
      this.onNavigate,
      this.loading = false,
      this.onMonthChanged});
  @override
  State<_DatedActivityCalendar> createState() => _DatedActivityCalendarState();
}

class _DatedActivityCalendarState extends State<_DatedActivityCalendar> {
  late DateTime _month;
  DateTime? _selected;
  final _calendarMotion = GlobalKey<_ChartEntranceState>();
  @override
  void initState() {
    super.initState();
    final date = widget.initialMonth ?? DateTime.now();
    _month = DateTime(date.year, date.month);
  }

  void _shift(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta);
      _selected = null;
    });
    _calendarMotion.currentState?.replay();
    widget.onMonthChanged?.call(_month);
  }

  Future<void> _chooseDate() async {
    final picked = await showEduFlowDatePicker(
        context: context,
        initialDate: _selected ?? _month,
        firstDate: DateTime(1900),
        lastDate: DateTime(2100, 12, 31),
        initialDatePickerMode: DatePickerMode.year,
        helpText: 'Choose year, month and date');
    if (picked == null || !mounted) return;
    final next = DateTime(picked.year, picked.month);
    final changed = next != _month;
    setState(() {
      _month = next;
      _selected = DateTime(picked.year, picked.month, picked.day);
    });
    _calendarMotion.currentState?.replay();
    if (changed) widget.onMonthChanged?.call(_month);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    final offset = _month.weekday - 1;
    final weeks = ((days + offset) / 7).ceil();
    final grouped = <int, List<DashboardDatedEvent>>{};
    for (final e in widget.events.where(
        (e) => e.date.year == _month.year && e.date.month == _month.month)) {
      grouped.putIfAbsent(e.date.day, () => []).add(e);
    }
    final selected = _selected?.day;
    final list = selected == null
        ? const <DashboardDatedEvent>[]
        : (grouped[selected] ?? []);
    final reduce = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final colors = [
      cs.surfaceContainerHighest,
      dark ? const Color(0xFF244862) : const Color(0xFFD4E6F9),
      dark ? const Color(0xFF275D92) : const Color(0xFF98C3F1),
      dark ? const Color(0xFF377DBE) : const Color(0xFF4E91DB),
      dark ? const Color(0xFF64ACF4) : const Color(0xFF1D5AAD),
    ];
    // The heatmap is a compact month, not an annual activity wall. Constrain
    // the month controls, date grid and legend together so wide cards do not
    // leave the chart stranded at the far left.
    final calendar = Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Expanded(
                        child: EduFlowMonthPickerButton(
                            month: _month, onPressed: _chooseDate)),
                    IconButton(
                        tooltip: 'Previous activity month',
                        onPressed: () => _shift(-1),
                        icon: const EduFlowIcon(Icons.chevron_left)),
                    IconButton(
                        tooltip: 'Next activity month',
                        onPressed: () => _shift(1),
                        icon: const EduFlowIcon(Icons.chevron_right)),
                  ]),
                  if (widget.loading)
                    const LinearProgressIndicator(minHeight: 2),
                  const SizedBox(height: 10),
                  _ChartEntrance(
                      key: _calendarMotion,
                      duration: const Duration(milliseconds: 480),
                      builder: (context, progress) =>
                          LayoutBuilder(builder: (context, c) {
                            const weekdayWidth = 36.0;
                            // Preserve the actual Mon–Sun weekday columns and week offsets.
                            // Use all the available width inside the bounded chart; date targets
                            // are at least 44dp tall, and as wide as this month's week count allows.
                            final cellWidth =
                                (c.maxWidth - weekdayWidth) / weeks;
                            final cellHeight = math.max(
                                44.0,
                                MediaQuery.textScalerOf(context).scale(16) +
                                    16);
                            return Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Column(children: [
                                    for (final day in [
                                      'Mon',
                                      '',
                                      'Wed',
                                      '',
                                      'Fri',
                                      '',
                                      'Sun'
                                    ])
                                      SizedBox(
                                          width: weekdayWidth,
                                          height: cellHeight,
                                          child: Align(
                                              alignment: Alignment.centerLeft,
                                              child: Text(day,
                                                  style: Theme.of(context)
                                                      .textTheme
                                                      .labelSmall)))
                                  ]),
                                  for (var w = 0; w < weeks; w++)
                                    Column(children: [
                                      for (var d = 0; d < 7; d++)
                                        Builder(builder: (context) {
                                          final day = w * 7 + d - offset + 1;
                                          if (day < 1 || day > days)
                                            return SizedBox(
                                                width: cellWidth,
                                                height: cellHeight);
                                          final count =
                                              grouped[day]?.length ?? 0;
                                          final date = DateTime(
                                              _month.year, _month.month, day);
                                          final label =
                                              '${DateFormat('MMM d').format(date)}: $count loaded items';
                                          return Tooltip(
                                              message: label,
                                              child: Semantics(
                                                  button: true,
                                                  selected: day == selected,
                                                  label: label,
                                                  child: InkWell(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              4),
                                                      onTap: () {
                                                        setState(() =>
                                                            _selected = date);
                                                        _calendarMotion
                                                            .currentState
                                                            ?.replay();
                                                      },
                                                      child: Padding(
                                                          padding:
                                                              const EdgeInsets
                                                                  .all(2),
                                                          child: SizedBox(
                                                              width:
                                                                  cellWidth - 4,
                                                              height:
                                                                  cellHeight -
                                                                      4,
                                                              child: Container(
                                                                alignment:
                                                                    Alignment
                                                                        .center,
                                                                decoration: BoxDecoration(
                                                                    color: Color.lerp(
                                                                        colors[
                                                                            0],
                                                                        colors[count.clamp(
                                                                            0,
                                                                            4)],
                                                                        progress),
                                                                    borderRadius:
                                                                        BorderRadius
                                                                            .circular(
                                                                                4),
                                                                    border: day ==
                                                                            selected
                                                                        ? Border.all(
                                                                            color:
                                                                                cs.primary,
                                                                            width: 2)
                                                                        : null),
                                                                child: Text(
                                                                    '$day',
                                                                    style: TextStyle(
                                                                        fontSize:
                                                                            12,
                                                                        fontWeight:
                                                                            FontWeight
                                                                                .w600,
                                                                        color: count >=
                                                                                3
                                                                            ? (dark && count >= 4
                                                                                ? Colors.black
                                                                                : Colors.white)
                                                                            : cs.onSurface)),
                                                              ))))));
                                        }),
                                    ]),
                                ]);
                          })),
                  const SizedBox(height: 8),
                  Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const Text('Less', style: TextStyle(fontSize: 10)),
                    const SizedBox(width: 4),
                    for (final color in colors)
                      Container(
                          width: 12,
                          height: 12,
                          margin: const EdgeInsets.all(1),
                          decoration: BoxDecoration(
                              color: color,
                              borderRadius: BorderRadius.circular(2))),
                    const SizedBox(width: 4),
                    const Text('More', style: TextStyle(fontSize: 10)),
                  ]),
                ])));
    if (selected == null) return calendar;
    final details =
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
            child: Text(DateFormat('MMM d').format(_selected!),
                style: const TextStyle(fontWeight: FontWeight.w700))),
        TextButton(
            onPressed: () => setState(() => _selected = null),
            child: const Text('Hide details')),
      ]),
      _DatedTimeline(events: list, onNavigate: widget.onNavigate),
    ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      calendar,
      const SizedBox(height: 12),
      AnimatedSize(
          duration: reduce ? Duration.zero : const Duration(milliseconds: 180),
          alignment: Alignment.topCenter,
          curve: Curves.easeOutCubic,
          child: details),
    ]);
  }
}
