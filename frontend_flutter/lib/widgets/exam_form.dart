import 'student_form_controls.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:eduflow_app/widgets/eduflow_date_picker.dart';
import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';

const examTypes = ['term', 'unit', 'final', 'quiz'];

String examTypeLabel(String t) => '${t[0].toUpperCase()}${t.substring(1)}';

DateTime? _parseExamDate(String? v) {
  final t = (v ?? '').trim();
  if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(t)) return null;
  final date = DateTime.tryParse(t);
  return date != null && _fmtExamDate(date) == t ? date : null;
}

String _fmtExamDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Add or edit an exam. Pass [initial] to edit. Returns the values to send, or null if cancelled.
Future<Map<String, dynamic>?> showExamForm(BuildContext context,
    {Map<String, dynamic>? initial}) {
  return showEduFlowForm<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => ExamForm(initial: initial),
  );
}

class ExamForm extends StatefulWidget {
  final Map<String, dynamic>? initial;
  const ExamForm({super.key, this.initial});

  @override
  State<ExamForm> createState() => _ExamFormState();
}

class _ExamFormState extends State<ExamForm> {
  final _key = GlobalKey<FormState>();
  bool _dirty = false;
  late final _name =
      TextEditingController(text: widget.initial?['name']?.toString() ?? '');
  late final _description = TextEditingController(
      text: widget.initial?['description']?.toString() ?? '');
  late final _start = TextEditingController(
      text: widget.initial?['start_date']?.toString() ?? '');
  late final _end = TextEditingController(
      text: widget.initial?['end_date']?.toString() ?? '');
  late String _type = examTypes.contains(widget.initial?['exam_type'])
      ? widget.initial!['exam_type']
      : 'term';

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    _start.dispose();
    _end.dispose();
    super.dispose();
  }

  Future<void> _pick(TextEditingController c) async {
    final picked = await showEduFlowDatePicker(
      context: context,
      initialDate: _parseExamDate(c.text) ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted)
      setState(() {
        c.text = _fmtExamDate(picked);
        _dirty = true;
      });
  }

  Widget _dateField(TextEditingController c, String label,
      String? Function(String?) validator) {
    return TextFormField(
      autovalidateMode: AutovalidateMode.onUserInteraction,
      controller: c,
      readOnly: true,
      onTap: () => _pick(c),
      decoration: InputDecoration(
        label: StudentFormLabel(label, required: true),
        hintText: 'Choose date',
        prefixIcon: const EduFlowIcon(Icons.calendar_month_outlined, size: 20),
        suffixIcon: IconButton(
            icon: const EduFlowIcon(Icons.calendar_today, size: 18),
            onPressed: () => _pick(c)),
      ),
      validator: validator,
    );
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    return EduFlowDirtyGuard(
        dirty: _dirty,
        child: EduFlowFormSheet(
          onClose: () => Navigator.of(context).maybePop(),
          title: editing ? 'Edit exam' : 'Add exam',
          subtitle: 'Schedule exam dates and examination type',
          icon: Icons.quiz_outlined,
          body: Form(
            key: _key,
            onChanged: () => setState(() => _dirty = true),
            autovalidateMode: AutovalidateMode.onUnfocus,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  controller: _name,
                  maxLength: 120,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    label: StudentFormLabel('Exam name', required: true),
                    hintText: 'e.g. Midterm Examination',
                    prefixIcon: EduFlowIcon(Icons.title_rounded, size: 20),
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Enter a name' : null,
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  value: _type,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Type',
                    prefixIcon: EduFlowIcon(Icons.category_outlined, size: 20),
                  ),
                  items: [
                    for (final t in examTypes)
                      DropdownMenuItem(value: t, child: Text(examTypeLabel(t)))
                  ],
                  onChanged: (v) => setState(() => _type = v ?? _type),
                ),
                const SizedBox(height: 14),
                _dateField(_start, 'Start date',
                    (v) => _parseExamDate(v) == null ? 'Use YYYY-MM-DD' : null),
                const SizedBox(height: 14),
                _dateField(_end, 'End date', (v) {
                  final e = _parseExamDate(v);
                  if (e == null) return 'Use YYYY-MM-DD';
                  final s = _parseExamDate(_start.text);
                  if (s != null && e.isBefore(s))
                    return 'End must not be before start';
                  return null;
                }),
                TextFormField(
                  controller: _description,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                      labelText: 'Description (optional)'),
                ),
                const SizedBox(height: 14),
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
                  'name': _name.text.trim(),
                  'exam_type': _type,
                  if (_description.text.trim().isNotEmpty ||
                      widget.initial?['description'] != null)
                    'description': _description.text.trim(),
                  'start_date': _start.text.trim(),
                  'end_date': _end.text.trim(),
                });
              },
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                EduFlowIcon(editing ? Icons.save_outlined : Icons.add,
                    size: 18),
                const SizedBox(width: 8),
                Flexible(child: Text(editing ? 'Save' : 'Add'))
              ]),
            ),
          ],
        ));
  }
}
