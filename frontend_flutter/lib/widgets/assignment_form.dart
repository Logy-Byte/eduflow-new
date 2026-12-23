import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:eduflow_app/widgets/eduflow_date_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';

/// Add or edit an assignment. The class and subject are chosen by the user from
/// [classes] and [subjects]; nothing is picked for them. Returns the values to
/// send, or null if cancelled.
Future<Map<String, dynamic>?> showAssignmentForm(
  BuildContext context, {
  required List<dynamic> classes,
  required List<dynamic> subjects,
  Map<String, dynamic>? initial,
}) {
  return showEduFlowPage<Map<String, dynamic>>(
    context: context,
    builder: (ctx) =>
        _AssignmentForm(classes: classes, subjects: subjects, initial: initial),
  );
}

class _AssignmentForm extends StatefulWidget {
  final List<dynamic> classes;
  final List<dynamic> subjects;
  final Map<String, dynamic>? initial;
  const _AssignmentForm(
      {required this.classes, required this.subjects, this.initial});

  @override
  State<_AssignmentForm> createState() => _AssignmentFormState();
}

class _AssignmentFormState extends State<_AssignmentForm> {
  final _key = GlobalKey<FormState>();
  bool _dirty = false;
  late final TextEditingController _title =
      TextEditingController(text: widget.initial?['title']?.toString() ?? '');
  late final TextEditingController _desc = TextEditingController(
      text: widget.initial?['description']?.toString() ?? '');
  late final TextEditingController _marks = TextEditingController(
      text: widget.initial?['max_marks']?.toString() ?? '');
  int? _classId;
  int? _subjectId;
  DateTime? _due;

  @override
  void initState() {
    super.initState();
    final c = widget.initial?['class_id'];
    final s = widget.initial?['subject_id'];
    if (c is int && widget.classes.any((x) => x['id'] == c)) _classId = c;
    if (s is int && widget.subjects.any((x) => x['id'] == s)) _subjectId = s;
    final d = widget.initial?['due_date'];
    if (d is String) _due = DateTime.tryParse(d)?.toLocal();
  }

  @override
  void dispose() {
    _title.dispose();
    _desc.dispose();
    _marks.dispose();
    super.dispose();
  }

  /// Subjects that belong to the chosen class, plus subjects not tied to any class.
  List<dynamic> get _subjectChoices => widget.subjects
      .where((s) =>
          _classId == null ||
          s['class_id'] == null ||
          s['class_id'] == _classId)
      .toList();

  bool _dateMissing = false;

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    if (widget.classes.isEmpty || widget.subjects.isEmpty) {
      return AlertDialog(
        title: const Text('Add a class and a subject first'),
        content: const Text(
            'An assignment belongs to a class and a subject. Create them on the Classes screen, then come back.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).maybePop(),
              child: const Text('OK'))
        ],
      );
    }
    return EduFlowDirtyGuard(
        dirty: _dirty,
        child: EduFlowFormSheet(
          onClose: () => Navigator.of(context).maybePop(),
          title: editing ? 'Edit assignment' : 'New assignment',
          subtitle: 'Set assignment title, subject, instructions, and due date',
          icon: Icons.assignment_outlined,
          body: Form(
            key: _key,
            onChanged: () => setState(() => _dirty = true),
            autovalidateMode: AutovalidateMode.onUserInteraction,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _title,
                  decoration: const InputDecoration(
                    labelText: 'Title',
                    prefixIcon: EduFlowIcon(Icons.edit_note_rounded, size: 20),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Enter a title' : null,
                ),
                const SizedBox(height: 14),
                EduFlowSearchSelect<int>(
                  value: _classId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Class',
                    prefixIcon: EduFlowIcon(Icons.school_outlined, size: 20),
                  ),
                  items: [
                    for (final c in widget.classes)
                      DropdownMenuItem<int>(
                          value: c['id'] as int,
                          child: Text('${c['name']} - ${c['section']}')),
                  ],
                  validator: (v) => v == null ? 'Choose a class' : null,
                  onChanged: (v) => setState(() {
                    _classId = v;
                    if (_subjectId != null &&
                        !_subjectChoices.any((s) => s['id'] == _subjectId)) {
                      _subjectId = null;
                    }
                  }),
                ),
                const SizedBox(height: 14),
                EduFlowSearchSelect<int>(
                  value: _subjectId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Subject',
                    prefixIcon: EduFlowIcon(Icons.menu_book_outlined, size: 20),
                  ),
                  items: [
                    for (final s in _subjectChoices)
                      DropdownMenuItem<int>(
                          value: s['id'] as int, child: Text('${s['name']}')),
                  ],
                  validator: (v) => v == null ? 'Choose a subject' : null,
                  onChanged: (v) => setState(() => _subjectId = v),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _desc,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Instructions (optional)',
                    prefixIcon:
                        EduFlowIcon(Icons.description_outlined, size: 20),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _marks,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Maximum marks',
                    prefixIcon: EduFlowIcon(Icons.grade_outlined, size: 20),
                  ),
                  validator: (v) {
                    final n = double.tryParse((v ?? '').trim());
                    return (n == null || !n.isFinite || n <= 0 || n > 10000)
                        ? 'Enter marks above 0 and up to 10000'
                        : null;
                  },
                ),
                const SizedBox(height: 14),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFF1B242E)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _dateMissing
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
                        color: _dateMissing
                            ? Theme.of(context).colorScheme.error
                            : Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Due Date',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: _dateMissing
                                    ? Theme.of(context).colorScheme.error
                                    : Theme.of(context)
                                        .colorScheme
                                        .onSurface
                                        .withOpacity(0.6),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _due == null
                                  ? 'Tap calendar to select due date'
                                  : DateFormat('EEE, dd MMM yyyy')
                                      .format(_due!),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: _dateMissing
                                    ? Theme.of(context).colorScheme.error
                                    : Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Pick due date',
                        icon: const EduFlowIcon(Icons.edit_calendar_outlined),
                        onPressed: () async {
                          final now = DateTime.now();
                          final picked = await showEduFlowDatePicker(
                            context: context,
                            initialDate: _due ?? now,
                            firstDate: DateTime(now.year - 1),
                            lastDate: DateTime(now.year + 3),
                          );
                          if (picked != null) {
                            setState(() {
                              _due = picked;
                              _dirty = true;
                              _dateMissing = false;
                            });
                          }
                        },
                      ),
                    ],
                  ),
                ),
                if (_dateMissing)
                  Padding(
                    padding: const EdgeInsets.only(left: 14, top: 4),
                    child: Text(
                      'Please select a due date',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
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
                final ok = _key.currentState!.validate();
                if (_due == null) setState(() => _dateMissing = true);
                if (!ok || _due == null) return;
                Navigator.pop(context, {
                  'class_id': _classId,
                  'subject_id': _subjectId,
                  'title': _title.text.trim(),
                  'description':
                      _desc.text.trim().isEmpty ? null : _desc.text.trim(),
                  'due_date': _due!.toIso8601String(),
                  'max_marks': double.parse(_marks.text.trim()),
                });
              },
              child: Text(editing ? 'Save' : 'Publish'),
            ),
          ],
        ));
  }
}
