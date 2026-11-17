import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Add or edit an assignment. The class and subject are chosen by the user from
/// [classes] and [subjects]; nothing is picked for them. Returns the values to
/// send, or null if cancelled.
Future<Map<String, dynamic>?> showAssignmentForm(
  BuildContext context, {
  required List<dynamic> classes,
  required List<dynamic> subjects,
  Map<String, dynamic>? initial,
}) {
  return showDialog<Map<String, dynamic>>(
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
              onPressed: () => Navigator.pop(context), child: const Text('OK'))
        ],
      );
    }
    return AlertDialog(
      title: Text(editing ? 'Edit assignment' : 'New assignment'),
      content: Form(
        key: _key,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _title,
                decoration: const InputDecoration(labelText: 'Title'),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Enter a title' : null,
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<int>(
                value: _classId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Class'),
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
                      !_subjectChoices.any((s) => s['id'] == _subjectId))
                    _subjectId = null;
                }),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<int>(
                value: _subjectId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Subject'),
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
                decoration:
                    const InputDecoration(labelText: 'Instructions (optional)'),
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _marks,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Maximum marks'),
                validator: (v) {
                  final n = double.tryParse((v ?? '').trim());
                  return (n == null || n <= 0 || n > 10000)
                      ? 'Enter marks above 0 and up to 10000'
                      : null;
                },
              ),
              const SizedBox(height: 14),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Due date'),
                subtitle: Text(
                  _due == null
                      ? 'Not chosen'
                      : DateFormat('EEE, dd MMM yyyy').format(_due!),
                  style: TextStyle(
                      color: _dateMissing
                          ? Theme.of(context).colorScheme.error
                          : null),
                ),
                trailing: IconButton(
                  tooltip: 'Pick due date',
                  icon: const Icon(Icons.calendar_month),
                  onPressed: () async {
                    final now = DateTime.now();
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: _due ?? now,
                      firstDate: DateTime(now.year - 1),
                      lastDate: DateTime(now.year + 3),
                    );
                    if (picked != null) {
                      setState(() {
                        _due = picked;
                        _dateMissing = false;
                      });
                    }
                  },
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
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
    );
  }
}
