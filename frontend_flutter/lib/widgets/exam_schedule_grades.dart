import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:eduflow_app/widgets/eduflow_date_picker.dart';
import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';
import 'academic_page.dart';
import 'eduflow_edit_guard.dart';

final _clock = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// What the user chose in the schedules dialog.
class ScheduleAction {
  final bool add;
  final Map<String, dynamic>? gradesFor;
  const ScheduleAction.add()
      : add = true,
        gradesFor = null;
  const ScheduleAction.grades(Map<String, dynamic> schedule)
      : add = false,
        gradesFor = schedule;
}

/// Lists the papers scheduled for one exam. Returns the action chosen, or null.
Future<ScheduleAction?> showSchedulesDialog(
  BuildContext context, {
  required String examName,
  required List<dynamic> schedules,
  required List<dynamic> classes,
  required List<dynamic> subjects,
  required bool canManage,
  required bool canGrade,
}) {
  String nameOf(List<dynamic> list, dynamic id, String Function(dynamic) f) {
    for (final x in list) {
      if (x['id'] == id) return f(x);
    }
    return '#$id';
  }

  return openAcademicPage<ScheduleAction>(
      context,
      (ctx) => AcademicPage(title: '$examName: schedule', children: [
            if (canManage)
              FilledButton.icon(
                  onPressed: () =>
                      Navigator.pop(ctx, const ScheduleAction.add()),
                  icon: const EduFlowIcon(Icons.add_rounded),
                  label: const Text('Add paper')),
            if (schedules.isEmpty)
              const Text('No papers are scheduled for this exam yet.'),
            for (final s in schedules)
              Card(
                  child: ListTile(
                      title: Text(nameOf(
                          subjects, s['subject_id'], (x) => '${x['name']}')),
                      subtitle: Text(
                          "${nameOf(classes, s['class_id'], (x) => '${x['name']} - ${x['section']}')} · ${s['exam_date']} ${s['start_time']}-${s['end_time']} · max ${s['max_marks']}, pass ${s['passing_marks']}"),
                      trailing: canGrade
                          ? TextButton(
                              child: const Text('Grades'),
                              onPressed: () => Navigator.pop(
                                  ctx,
                                  ScheduleAction.grades(
                                      Map<String, dynamic>.from(s as Map))))
                          : null)),
          ]));
}

/// Add one paper to an exam. Returns the values to send (without exam_id).
Future<Map<String, dynamic>?> showScheduleForm(
  BuildContext context, {
  required List<dynamic> classes,
  required List<dynamic> subjects,
  DateTime? today,
}) {
  return showEduFlowPage<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _ScheduleForm(
        classes: classes, subjects: subjects, today: today ?? DateTime.now()),
  );
}

class _ScheduleForm extends StatefulWidget {
  final List<dynamic> classes;
  final List<dynamic> subjects;
  final DateTime today;
  const _ScheduleForm(
      {required this.classes, required this.subjects, required this.today});

  @override
  State<_ScheduleForm> createState() => _ScheduleFormState();
}

class _ScheduleFormState extends State<_ScheduleForm> {
  final _key = GlobalKey<FormState>();
  bool _dirty = false;
  final _start = TextEditingController();
  final _end = TextEditingController();
  final _max = TextEditingController();
  final _pass = TextEditingController();
  int? _classId;
  int? _subjectId;
  DateTime? _date;

  @override
  void dispose() {
    for (final c in [_start, _end, _max, _pass]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final subjects = widget.subjects
        .where((s) => s['class_id'] == null || s['class_id'] == _classId)
        .toList();
    return EduFlowDirtyGuard(
        dirty: _dirty,
        child: EduFlowFormSheet(
          onClose: () => Navigator.of(context).maybePop(),
          title: 'Add paper',
          subtitle: 'Schedule exam subject paper, timings, and pass criteria',
          icon: Icons.description_outlined,
          body: Form(
            key: _key,
            onChanged: () => setState(() => _dirty = true),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                EduFlowSearchSelect<int>(
                  value: _classId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Class',
                    prefixIcon: EduFlowIcon(Icons.school_outlined, size: 20),
                  ),
                  items: widget.classes
                      .map((c) => DropdownMenuItem<int>(
                          value: c['id'] as int,
                          child: Text('${c['name']} - ${c['section']}')))
                      .toList(),
                  onChanged: (v) => setState(() {
                    _classId = v;
                    _subjectId = null;
                  }),
                  validator: (v) => v == null ? 'Choose a class' : null,
                ),
                const SizedBox(height: 14),
                EduFlowSearchSelect<int>(
                  value: _subjectId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Subject',
                    prefixIcon: EduFlowIcon(Icons.menu_book_outlined, size: 20),
                  ),
                  items: subjects
                      .map((s) => DropdownMenuItem<int>(
                          value: s['id'] as int, child: Text('${s['name']}')))
                      .toList(),
                  onChanged: (v) => setState(() => _subjectId = v),
                  validator: (v) => v == null ? 'Choose a subject' : null,
                ),
                const SizedBox(height: 14),
                FormField<DateTime>(
                  validator: (_) =>
                      _date == null ? 'Choose the exam date' : null,
                  builder: (state) => Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: Theme.of(context).brightness == Brightness.dark
                          ? const Color(0xFF1B242E)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: state.hasError
                            ? Theme.of(context).colorScheme.error
                            : (Theme.of(context).brightness == Brightness.dark
                                ? const Color(0xFF34404B)
                                : const Color(0xFFE2E8F0)),
                      ),
                    ),
                    child: Row(
                      children: [
                        EduFlowIcon(
                          Icons.calendar_month_outlined,
                          size: 20,
                          color: state.hasError
                              ? Theme.of(context).colorScheme.error
                              : Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Exam Date',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: state.hasError
                                      ? Theme.of(context).colorScheme.error
                                      : Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withOpacity(0.6),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                state.hasError
                                    ? state.errorText!
                                    : (_date == null
                                        ? 'Tap calendar to choose'
                                        : _ymd(_date!)),
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: state.hasError
                                      ? Theme.of(context).colorScheme.error
                                      : Theme.of(context).colorScheme.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Pick date',
                          icon: const EduFlowIcon(Icons.edit_calendar_outlined),
                          onPressed: () async {
                            final d = await showEduFlowDatePicker(
                              context: context,
                              initialDate: widget.today,
                              firstDate: widget.today
                                  .subtract(const Duration(days: 365)),
                              lastDate:
                                  widget.today.add(const Duration(days: 730)),
                            );
                            if (d != null) {
                              setState(() {
                                _date = d;
                                _dirty = true;
                              });
                              state.didChange(d);
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _start,
                  decoration: const InputDecoration(
                    labelText: 'Start time',
                    hintText: '09:00',
                    prefixIcon:
                        EduFlowIcon(Icons.access_time_rounded, size: 20),
                  ),
                  validator: (v) => _clock.hasMatch((v ?? '').trim())
                      ? null
                      : 'Use 24 hour time like 09:00',
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _end,
                  decoration: const InputDecoration(
                    labelText: 'End time',
                    hintText: '12:00',
                    prefixIcon: EduFlowIcon(Icons.timer_off_outlined, size: 20),
                  ),
                  validator: (v) {
                    final e = (v ?? '').trim();
                    if (!_clock.hasMatch(e))
                      return 'Use 24 hour time like 12:00';
                    final s = _start.text.trim();
                    if (_clock.hasMatch(s) && e.compareTo(s) <= 0) {
                      return 'End must be after the start';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _max,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Maximum marks',
                    hintText: 'e.g. 100',
                    prefixIcon: EduFlowIcon(Icons.grade_outlined, size: 20),
                  ),
                  validator: (v) {
                    final n = double.tryParse((v ?? '').trim());
                    return (n == null || !n.isFinite || n <= 0)
                        ? 'Enter more than 0'
                        : null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _pass,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Passing marks',
                    hintText: 'e.g. 35',
                    prefixIcon: EduFlowIcon(Icons.check_circle_outline_rounded,
                        size: 20),
                  ),
                  validator: (v) {
                    final n = double.tryParse((v ?? '').trim());
                    final m = double.tryParse(_max.text.trim());
                    if (n == null || !n.isFinite || n < 0)
                      return 'Enter 0 or more';
                    if (m != null && n > m)
                      return 'Cannot be above the maximum';
                    return null;
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('Cancel'),
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed: () {
                if (!_key.currentState!.validate()) return;
                Navigator.pop(context, {
                  'class_id': _classId,
                  'subject_id': _subjectId,
                  'exam_date': _ymd(_date!),
                  'start_time': _start.text.trim(),
                  'end_time': _end.text.trim(),
                  'max_marks': double.parse(_max.text.trim()),
                  'passing_marks': double.parse(_pass.text.trim()),
                });
              },
              child: const Text('Add'),
            ),
          ],
        ));
  }
}

/// Enter marks for the students of one paper. Rows left empty are skipped.
/// The grade letter is typed by the teacher, never guessed. Returns the
/// `grades` list for the batch request, or null if cancelled.
Future<List<Map<String, dynamic>>?> showGradeEntry(
  BuildContext context, {
  required String title,
  required double maxMarks,
  required List<dynamic> students,
  required List<dynamic> existing,
}) {
  return showEduFlowPage<List<Map<String, dynamic>>>(
    context: context,
    builder: (ctx) => _GradeEntry(
        title: title,
        maxMarks: maxMarks,
        students: students,
        existing: existing),
  );
}

class _GradeEntry extends StatefulWidget {
  final String title;
  final double maxMarks;
  final List<dynamic> students;
  final List<dynamic> existing;
  const _GradeEntry(
      {required this.title,
      required this.maxMarks,
      required this.students,
      required this.existing});

  @override
  State<_GradeEntry> createState() => _GradeEntryState();
}

class _GradeEntryState extends State<_GradeEntry> {
  final _key = GlobalKey<FormState>();
  bool _dirty = false;
  final Map<int, TextEditingController> _marks = {};
  final Map<int, TextEditingController> _letter = {};

  @override
  void initState() {
    super.initState();
    for (final s in widget.students) {
      final id = s['id'] as int;
      Map? g;
      for (final e in widget.existing) {
        if (e['student_id'] == id) g = e as Map;
      }
      _marks[id] = TextEditingController(
          text: g == null ? '' : '${g['marks_obtained']}');
      _letter[id] =
          TextEditingController(text: g == null ? '' : '${g['grade_letter']}');
    }
  }

  @override
  void dispose() {
    for (final c in [..._marks.values, ..._letter.values]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return EduFlowDirtyGuard(
        dirty: _dirty,
        child: EduFlowFormSheet(
          onClose: () => Navigator.of(context).maybePop(),
          title: widget.title,
          icon: Icons.grade_outlined,
          body: SizedBox(
            width: double.infinity,
            child: widget.students.isEmpty
                ? const Text('This class has no students yet.')
                : Form(
                    key: _key,
                    onChanged: () => setState(() => _dirty = true),
                    child: Column(
                      children: [
                        for (final s in widget.students)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('${s['full_name']}',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600)),
                                Row(children: [
                                  Expanded(
                                    child: TextFormField(
                                      controller: _marks[s['id'] as int],
                                      keyboardType:
                                          const TextInputType.numberWithOptions(
                                              decimal: true),
                                      decoration: InputDecoration(
                                          labelText: 'Marks',
                                          helperText: 'of ${widget.maxMarks}'),
                                      onChanged: (v) {
                                        final n = double.tryParse(v.trim());
                                        final id = s['id'] as int;
                                        if (n == null ||
                                            !n.isFinite ||
                                            widget.maxMarks <= 0) return;
                                        final pct = n / widget.maxMarks * 100;
                                        final letter = pct >= 90
                                            ? 'A+'
                                            : pct >= 80
                                                ? 'A'
                                                : pct >= 70
                                                    ? 'B+'
                                                    : pct >= 60
                                                        ? 'B'
                                                        : pct >= 50
                                                            ? 'C'
                                                            : pct >= 35
                                                                ? 'D'
                                                                : 'F';
                                        _letter[id]!.text = letter;
                                      },
                                      validator: (v) {
                                        final t = (v ?? '').trim();
                                        if (t.isEmpty) return null;
                                        final n = double.tryParse(t);
                                        if (n == null ||
                                            !n.isFinite ||
                                            n < 0 ||
                                            n > widget.maxMarks) {
                                          return '0 to ${widget.maxMarks}';
                                        }
                                        return null;
                                      },
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  SizedBox(
                                    width: 80,
                                    child: TextFormField(
                                      controller: _letter[s['id'] as int],
                                      decoration: const InputDecoration(
                                        labelText: 'Grade',
                                        hintText: 'auto',
                                      ),
                                    ),
                                  ),
                                ]),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Text('Cancel')),
            if (widget.students.isNotEmpty)
              FilledButton(
                onPressed: () {
                  if (!_key.currentState!.validate()) return;
                  final out = <Map<String, dynamic>>[];
                  for (final s in widget.students) {
                    final id = s['id'] as int;
                    final m = _marks[id]!.text.trim();
                    if (m.isEmpty) continue;
                    out.add({
                      'student_id': id,
                      'marks_obtained': double.parse(m),
                      'grade_letter': _letter[id]!.text.trim(),
                    });
                  }
                  Navigator.pop(context, out);
                },
                child: const Text('Save marks'),
              ),
          ],
        ));
  }
}
