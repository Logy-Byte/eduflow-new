import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';
import 'academic_page.dart';
import 'eduflow_edit_guard.dart';

/// Lists the submissions for one assignment. Returns the submission chosen
/// for grading, or null if closed.
Future<Map<String, dynamic>?> showSubmissionsDialog(
  BuildContext context, {
  required String title,
  required double maxMarks,
  required List<dynamic> submissions,
  required bool canGrade,
}) {
  return openAcademicPage<Map<String, dynamic>>(
      context,
      (ctx) => AcademicPage(
              title: title,
              subtitle: 'Read student work and review grade status.',
              children: [
                if (submissions.isEmpty)
                  const Text('No one has submitted yet.'),
                for (final s in submissions)
                  Card(
                      child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                    "${s['student_name'] ?? 'Student'}${s['roll_number'] != null ? ' (${s['roll_number']})' : ''}",
                                    style: Theme.of(ctx).textTheme.titleSmall),
                                const SizedBox(height: 6),
                                if ((s['content'] ?? '').toString().isNotEmpty)
                                  Text('${s['content']}'),
                                Text(s['marks_awarded'] == null
                                    ? 'Not graded'
                                    : 'Graded: ${s['marks_awarded']} of $maxMarks'),
                                if ((s['feedback'] ?? '').toString().isNotEmpty)
                                  Text('Feedback: ${s['feedback']}'),
                                if (canGrade)
                                  Align(
                                      alignment: Alignment.centerRight,
                                      child: TextButton(
                                          onPressed: () => Navigator.pop(
                                              ctx,
                                              Map<String, dynamic>.from(
                                                  s as Map)),
                                          child: Text(s['marks_awarded'] == null
                                              ? 'Grade'
                                              : 'Change grade'))),
                              ]))),
              ]));
}

/// Marks and feedback for one submission. Returns the request body or null.
Future<Map<String, dynamic>?> showGradeSubmissionForm(
  BuildContext context, {
  required double maxMarks,
  Map<String, dynamic>? current,
}) {
  return showEduFlowPage<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _GradeForm(maxMarks: maxMarks, current: current),
  );
}

class _GradeForm extends StatefulWidget {
  final double maxMarks;
  final Map<String, dynamic>? current;
  const _GradeForm({required this.maxMarks, this.current});

  @override
  State<_GradeForm> createState() => _GradeFormState();
}

class _GradeFormState extends State<_GradeForm> {
  final _key = GlobalKey<FormState>();
  bool _dirty = false;
  late final TextEditingController _marks = TextEditingController(
      text: widget.current?['marks_awarded'] == null
          ? ''
          : '${widget.current!['marks_awarded']}');
  late final TextEditingController _feedback =
      TextEditingController(text: '${widget.current?['feedback'] ?? ''}');

  @override
  void dispose() {
    _marks.dispose();
    _feedback.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return EduFlowDirtyGuard(
        dirty: _dirty,
        child: EduFlowFormSheet(
          onClose: () => Navigator.of(context).maybePop(),
          title: 'Grade submission',
          subtitle:
              'Score student response out of ${widget.maxMarks} and leave teacher feedback',
          icon: Icons.grade_outlined,
          body: Form(
            key: _key,
            onChanged: () => setState(() => _dirty = true),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _marks,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Marks',
                    helperText: 'Out of ${widget.maxMarks}',
                    prefixIcon:
                        const EduFlowIcon(Icons.star_outline_rounded, size: 20),
                  ),
                  validator: (v) {
                    final n = double.tryParse((v ?? '').trim());
                    return (n == null ||
                            !n.isFinite ||
                            n < 0 ||
                            n > widget.maxMarks)
                        ? 'Enter 0 to ${widget.maxMarks}'
                        : null;
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _feedback,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Feedback (optional)',
                    hintText: 'Add constructive feedback or suggestions...',
                    prefixIcon: EduFlowIcon(Icons.comment_outlined, size: 20),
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
                if (!_key.currentState!.validate()) return;
                final fb = _feedback.text.trim();
                Navigator.pop(context, {
                  'marks_awarded': double.parse(_marks.text.trim()),
                  if (fb.isNotEmpty) 'feedback': fb,
                });
              },
              child: const Text('Save grade'),
            ),
          ],
        ));
  }
}
