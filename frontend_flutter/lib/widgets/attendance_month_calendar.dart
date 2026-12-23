import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:eduflow_app/widgets/eduflow_date_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Calendar for actual recorded attendance only. Unrecorded days remain blank.
class AttendanceMonthCalendar extends StatefulWidget {
  const AttendanceMonthCalendar(
      {super.key,
      required this.records,
      this.approvedLeaves = const [],
      this.initialMonth});
  final List<Map<String, dynamic>> records;
  final List<Map<String, dynamic>> approvedLeaves;
  final DateTime? initialMonth;
  @override
  State<AttendanceMonthCalendar> createState() =>
      _AttendanceMonthCalendarState();
}

class _AttendanceMonthCalendarState extends State<AttendanceMonthCalendar> {
  late DateTime _month;
  DateTime? _selected;
  final Map<DateTime, Set<String>> _byDay = {};
  DateTime _date(DateTime d) => DateTime(d.year, d.month, d.day);
  void _index() {
    _byDay.clear();
    for (final r in widget.records) {
      final day = DateTime.tryParse(
          (r['date'] ?? r['attendance_date'] ?? r['day'] ?? '').toString());
      if (day == null) continue;
      final status = (r['status'] ?? r['attendance_status'] ?? '')
          .toString()
          .trim()
          .toLowerCase();
      if (status.isEmpty) continue;
      final code = switch (status) {
        'present' || 'p' => 'Present',
        'absent' || 'a' => 'Absent',
        'leave' || 'on_leave' || 'approved_leave' || 'l' => 'Leave',
        'late' => 'Late',
        'excused' => 'Excused',
        _ => status.replaceAll('_', ' '),
      };
      _byDay.putIfAbsent(_date(day), () => <String>{}).add(code);
    }
    // An approved leave range is authoritative leave data, not inferred
    // absence. Keep conflicting recorded statuses visible on the same date.
    for (final leave in widget.approvedLeaves) {
      if ((leave['status'] ?? '').toString().toLowerCase() != 'approved')
        continue;
      final start = DateTime.tryParse((leave['start_date'] ?? '').toString()),
          end = DateTime.tryParse((leave['end_date'] ?? '').toString());
      if (start == null ||
          end == null ||
          end.isBefore(start) ||
          end.difference(start).inDays > 3660) continue;
      for (var day = _date(start);
          !day.isAfter(_date(end));
          day = DateTime(day.year, day.month, day.day + 1)) {
        _byDay.putIfAbsent(day, () => <String>{}).add('Leave');
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _index();
    final dates = _byDay.keys.toList()..sort();
    final initial =
        widget.initialMonth ?? (dates.isEmpty ? DateTime.now() : dates.last);
    _month = DateTime(initial.year, initial.month);
  }

  @override
  void didUpdateWidget(covariant AttendanceMonthCalendar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (identical(oldWidget.records, widget.records) &&
        identical(oldWidget.approvedLeaves, widget.approvedLeaves)) return;
    final previouslyEmpty = _byDay.isEmpty;
    _index();
    if (previouslyEmpty &&
        _byDay.isNotEmpty &&
        _selected == null &&
        widget.initialMonth == null) {
      final latest = (_byDay.keys.toList()..sort()).last;
      _month = DateTime(latest.year, latest.month);
    }
  }

  Color _color(String status, ColorScheme c) => switch (status) {
        'Present' => const Color(0xFF138A53),
        'Absent' => c.error,
        'Leave' || 'Late' || 'Excused' => const Color(0xFFDA790E),
        _ => c.onSurfaceVariant,
      };
  void _move(int delta) => setState(() {
        _month = DateTime(_month.year, _month.month + delta);
        _selected = null;
      });
  Future<void> _pick() async {
    final earliest =
        _byDay.keys.fold<DateTime>(_month, (a, b) => a.isBefore(b) ? a : b);
    final latest =
        _byDay.keys.fold<DateTime>(_month, (a, b) => a.isAfter(b) ? a : b);
    final first = DateTime(earliest.year < 1900 ? earliest.year : 1900);
    final last = DateTime(latest.year > 2100 ? latest.year : 2100, 12, 31);
    final picked = await showEduFlowDatePicker(
        context: context,
        initialDate: _selected ?? _month,
        firstDate: first,
        lastDate: last,
        initialDatePickerMode: DatePickerMode.year,
        helpText: 'Choose year, month and date');
    if (picked != null && mounted)
      setState(() {
        _selected = _date(picked);
        _month = DateTime(picked.year, picked.month);
      });
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final days = DateTime(_month.year, _month.month + 1, 0).day;
    final start = _month.weekday % 7;
    final reduce = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final selection = _selected == null ? null : _byDay[_selected!];
    // Calendar days must stay readable at enlarged text, including two-digit
    // days and multiple status dots. Use the same row height for blank cells.
    final labelSize = Theme.of(context).textTheme.bodySmall?.fontSize ?? 12;
    final scaled = MediaQuery.textScalerOf(context).scale(labelSize);
    final cellHeight = (scaled * 1.6 + 20).clamp(44.0, 100.0).toDouble();
    Widget legend(String label) =>
        Row(mainAxisSize: MainAxisSize.min, children: [
          Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                  color: _color(label, c), shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Text(label, style: Theme.of(context).textTheme.labelSmall)
        ]);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
          padding: const EdgeInsets.all(12),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              IconButton(
                  tooltip: 'Previous month',
                  onPressed: () => _move(-1),
                  icon:
                      const EduFlowIcon(Icons.chevron_left_rounded, size: 22)),
              Expanded(
                  child: EduFlowMonthPickerButton(
                      month: _month, onPressed: _pick)),
              IconButton(
                  tooltip: 'Next month',
                  onPressed: () => _move(1),
                  icon:
                      const EduFlowIcon(Icons.chevron_right_rounded, size: 22)),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              for (final day in const [
                'Su',
                'Mo',
                'Tu',
                'We',
                'Th',
                'Fr',
                'Sa'
              ])
                Expanded(
                    child: Center(
                        child: Text(day,
                            style: Theme.of(context).textTheme.labelSmall)))
            ]),
            const SizedBox(height: 5),
            AnimatedSwitcher(
                duration:
                    reduce ? Duration.zero : const Duration(milliseconds: 160),
                child: Column(
                    key: ValueKey('${_month.year}-${_month.month}'),
                    children: [
                      for (int row = 0; row < (start + days + 6) ~/ 7; row++)
                        Row(children: [
                          for (int column = 0; column < 7; column++)
                            Expanded(child: Builder(builder: (ctx) {
                              final n = row * 7 + column - start + 1;
                              if (n < 1 || n > days)
                                return SizedBox(height: cellHeight + 2);
                              final date =
                                  DateTime(_month.year, _month.month, n);
                              final statuses = _byDay[date] ?? const <String>{};
                              final selected = _selected == date;
                              final fill = statuses.length == 1
                                  ? _color(statuses.first, c)
                                      .withValues(alpha: .14)
                                  : Colors.transparent;
                              return Semantics(
                                button: true,
                                selected: selected,
                                label:
                                    '${DateFormat.yMMMd().format(date)}: ${statuses.isEmpty ? 'No record' : statuses.join(', ')}',
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(9),
                                  onTap: () => setState(() => _selected = date),
                                  child: AnimatedContainer(
                                    duration: reduce
                                        ? Duration.zero
                                        : const Duration(milliseconds: 160),
                                    height: cellHeight,
                                    margin: const EdgeInsets.all(1),
                                    decoration: BoxDecoration(
                                        color: fill,
                                        borderRadius: BorderRadius.circular(9),
                                        border: selected
                                            ? Border.all(
                                                color: c.primary, width: 2)
                                            : null),
                                    child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Flexible(
                                              child: FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Text('$n',
                                                      maxLines: 1,
                                                      softWrap: false,
                                                      style: Theme.of(context)
                                                          .textTheme
                                                          .bodySmall
                                                          ?.copyWith(
                                                              fontWeight: selected
                                                                  ? FontWeight
                                                                      .bold
                                                                  : null)))),
                                          if (statuses.isNotEmpty)
                                            Wrap(spacing: 2, children: [
                                              for (final s in statuses.take(3))
                                                Container(
                                                    width: 5,
                                                    height: 5,
                                                    decoration: BoxDecoration(
                                                        color: _color(s, c),
                                                        shape: BoxShape.circle))
                                            ]),
                                        ]),
                                  ),
                                ),
                              );
                            }))
                        ]),
                    ])),
            const SizedBox(height: 12),
            Wrap(spacing: 14, runSpacing: 8, children: [
              legend('Present'),
              legend('Absent'),
              legend('Leave'),
              if (_byDay.values.any((s) => s.contains('Late'))) legend('Late'),
              if (_byDay.values.any((s) => s.contains('Excused')))
                legend('Excused')
            ]),
            if (_selected != null)
              Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                      '${DateFormat.yMMMd().format(_selected!)} · ${selection?.join(', ') ?? 'No record'}',
                      style: Theme.of(context).textTheme.bodySmall)),
          ])),
    );
  }
}
