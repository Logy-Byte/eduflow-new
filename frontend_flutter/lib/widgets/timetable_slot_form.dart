import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';

final _time = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

/// Add a timetable session for one class on one day. Returns the values to
/// send (without class_id, day_of_week or shift_id, which the screen adds),
/// or null if cancelled.
Future<Map<String, dynamic>?> showTimetableSlotForm(
  BuildContext context, {
  required List<dynamic> subjects,
  required List<dynamic> teachers,
}) {
  return showEduFlowModal<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _SlotForm(subjects: subjects, teachers: teachers),
  );
}

class _SlotForm extends StatefulWidget {
  final List<dynamic> subjects;
  final List<dynamic> teachers;
  const _SlotForm({required this.subjects, required this.teachers});

  @override
  State<_SlotForm> createState() => _SlotFormState();
}

class _SlotFormState extends State<_SlotForm> {
  final _key = GlobalKey<FormState>();
  final _period = TextEditingController();
  final _start = TextEditingController();
  final _end = TextEditingController();
  int? _subjectId;
  int? _teacherId;

  @override
  void dispose() {
    _period.dispose();
    _start.dispose();
    _end.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return EduFlowFormSheet(
      title: 'Add session',
      subtitle: 'Schedule subject session time and assign teacher',
      icon: Icons.schedule_rounded,
      body: Form(
        key: _key,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<int>(
              value: _subjectId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Subject',
                prefixIcon: Icon(Icons.menu_book_outlined, size: 20),
              ),
              items: widget.subjects
                  .map((s) => DropdownMenuItem<int>(
                      value: s['id'] as int,
                      child: Text('${s['name']}')))
                  .toList(),
              onChanged: (v) => setState(() => _subjectId = v),
              validator: (v) => v == null ? 'Choose a subject' : null,
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<int>(
              value: _teacherId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Faculty (optional)',
                prefixIcon: Icon(Icons.person_outline_rounded, size: 20),
              ),
              items: widget.teachers
                  .map((t) => DropdownMenuItem<int>(
                      value: t['user_id'] as int,
                      child: Text('${t['full_name']}')))
                  .toList(),
              onChanged: (v) => setState(() => _teacherId = v),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _period,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Period number (1 to 8)',
                hintText: 'e.g. 1',
                prefixIcon: Icon(Icons.format_list_numbered_rounded, size: 20),
              ),
              validator: (v) {
                final n = int.tryParse((v ?? '').trim());
                return (n == null || n < 1 || n > 8)
                    ? 'Enter a number from 1 to 8'
                    : null;
              },
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _start,
              decoration: const InputDecoration(
                labelText: 'Start time',
                hintText: '09:00',
                prefixIcon: Icon(Icons.access_time_rounded, size: 20),
              ),
              validator: (v) => _time.hasMatch((v ?? '').trim())
                  ? null
                  : 'Use 24 hour time like 09:00',
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _end,
              decoration: const InputDecoration(
                labelText: 'End time',
                hintText: '09:45',
                prefixIcon: Icon(Icons.timer_off_outlined, size: 20),
              ),
              validator: (v) {
                final e = (v ?? '').trim();
                if (!_time.hasMatch(e)) return 'Use 24 hour time like 09:45';
                final s = _start.text.trim();
                if (_time.hasMatch(s) && e.compareTo(s) <= 0) {
                  return 'End must be after the start';
                }
                return null;
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        const SizedBox(width: 8),
        FilledButton(
          onPressed: () {
            if (!_key.currentState!.validate()) return;
            Navigator.pop(context, {
              'subject_id': _subjectId,
              if (_teacherId != null) 'teacher_id': _teacherId,
              'period_number': int.parse(_period.text.trim()),
              'start_time': _start.text.trim(),
              'end_time': _end.text.trim(),
            });
          },
          child: const Text('Add'),
        ),
      ],
    );
  }
}
