import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';

import '../core/hierarchy_adapter.dart';

/// A read-only week projected from the supplied faculty slots. Rows exist only
/// for periods the service returned; a blank cell never claims a lecture.
class FacultyWeeklyTimetable extends StatefulWidget {
  final List<Map<String, dynamic>> slots;

  const FacultyWeeklyTimetable({super.key, required this.slots});

  @override
  State<FacultyWeeklyTimetable> createState() => _FacultyWeeklyTimetableState();
}

class _FacultyWeeklyTimetableState extends State<FacultyWeeklyTimetable> {
  final _scroll = ScrollController();
  static const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  String _value(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? '—' : text;
  }

  String _details(Map<String, dynamic> slot) => [
        slot['class_name'],
        if (slot['room_number'] != null) 'Room ${_value(slot['room_number'])}',
        if (slot['start_time'] != null || slot['end_time'] != null)
          '${_value(slot['start_time'])}–${_value(slot['end_time'])}',
      ].where((v) => v != null && v.toString().trim().isNotEmpty).join(' · ');

  Widget _slot(BuildContext context, Map<String, dynamic> slot) {
    final cs = Theme.of(context).colorScheme;
    final details = _details(slot);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: cs.primaryContainer.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_value(slot['subject_name']),
            style: TextStyle(
                color: cs.onPrimaryContainer,
                fontWeight: FontWeight.w800,
                fontSize: 12)),
        if (details.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(details,
              style: TextStyle(color: cs.onSurfaceVariant, fontSize: 11))
        ],
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final grid = <int, Map<int, List<Map<String, dynamic>>>>{};
    final unplaced = <Map<String, dynamic>>[];
    for (final slot in widget.slots) {
      final day = HierarchyAdapter.asInt(slot['day_of_week']);
      final period = HierarchyAdapter.asInt(slot['period_number']);
      if (day == null ||
          day < 0 ||
          day >= weekdays.length ||
          period == null ||
          period <= 0) {
        unplaced.add(slot);
        continue;
      }
      grid.putIfAbsent(period, () => {}).putIfAbsent(day, () => []).add(slot);
    }
    final periods = grid.keys.toList()..sort();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (periods.isEmpty)
        Text('No timetable lectures with a recorded weekday and period.',
            style: TextStyle(color: cs.onSurfaceVariant))
      else ...[
        Text('Recorded weekly periods · Blank means no loaded lecture',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: cs.onSurfaceVariant)),
        const SizedBox(height: 8),
        LayoutBuilder(builder: (context, constraints) {
          final periodWidth =
              math.max(60.0, MediaQuery.textScalerOf(context).scale(45));
          final innerWidth = math.max(0.0, constraints.maxWidth - 2);
          final dayWidth = math.max(MediaQuery.textScalerOf(context).scale(115),
              (innerWidth - periodWidth) / weekdays.length);
          final totalWidth = periodWidth + dayWidth * weekdays.length;
          final overflowing = totalWidth > innerWidth + .5;
          Widget header(String text) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 12),
              child: Text(text,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 12)));
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (overflowing)
                  Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(children: [
                        EduFlowIcon(Icons.swipe_outlined,
                            size: 16, color: cs.onSurfaceVariant),
                        const SizedBox(width: 6),
                        Expanded(
                            child: Text('Swipe sideways to view the full week',
                                style: TextStyle(
                                    fontSize: 11, color: cs.onSurfaceVariant))),
                      ])),
                Container(
                  decoration: BoxDecoration(
                      border: Border.all(color: cs.outlineVariant),
                      borderRadius: BorderRadius.circular(12)),
                  clipBehavior: Clip.antiAlias,
                  child: Scrollbar(
                    controller: _scroll,
                    thickness: 2,
                    radius: const Radius.circular(8),
                    thumbVisibility: overflowing,
                    notificationPredicate: (notification) =>
                        notification.metrics.axis == Axis.horizontal,
                    child: SingleChildScrollView(
                      key: const ValueKey('faculty-timetable-scroll'),
                      controller: _scroll,
                      scrollDirection: Axis.horizontal,
                      child: Padding(
                        padding: EdgeInsets.only(bottom: overflowing ? 8 : 0),
                        child: SizedBox(
                          width: totalWidth,
                          child: Table(
                            key: const ValueKey('faculty-weekly-timetable'),
                            defaultVerticalAlignment:
                                TableCellVerticalAlignment.top,
                            columnWidths: {
                              0: FixedColumnWidth(periodWidth),
                              for (var i = 1; i <= weekdays.length; i++)
                                i: FixedColumnWidth(dayWidth)
                            },
                            border: TableBorder.symmetric(
                              inside: BorderSide(
                                  color:
                                      cs.outlineVariant.withValues(alpha: .7)),
                            ),
                            children: [
                              TableRow(
                                decoration: BoxDecoration(
                                    color: cs.surfaceContainerHighest),
                                children: [
                                  header('Period'),
                                  for (final day in weekdays) header(day)
                                ],
                              ),
                              for (final period in periods)
                                TableRow(children: [
                                  TableCell(
                                      verticalAlignment:
                                          TableCellVerticalAlignment.middle,
                                      child: header('P$period')),
                                  for (var day = 0;
                                      day < weekdays.length;
                                      day++)
                                    if (grid[period]![day]
                                        case final List<Map<String, dynamic>>
                                            records)
                                      Padding(
                                          padding: const EdgeInsets.all(5),
                                          child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                for (final slot in records)
                                                  _slot(context, slot)
                                              ]))
                                    else
                                      Semantics(
                                          label:
                                              '${weekdays[day]} period $period: no loaded lecture',
                                          child: Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                      vertical: 14),
                                              child: Text('—',
                                                  textAlign: TextAlign.center,
                                                  style: TextStyle(
                                                      color: cs
                                                          .onSurfaceVariant)))),
                                ]),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ]);
        }),
      ],
      if (unplaced.isNotEmpty) ...[
        const SizedBox(height: 16),
        Text('Schedule details unavailable',
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w800)),
        Text('These loaded lectures are missing a valid weekday or period.',
            style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
        const SizedBox(height: 8),
        for (final slot in unplaced) _slot(context, slot),
      ],
    ]);
  }
}
