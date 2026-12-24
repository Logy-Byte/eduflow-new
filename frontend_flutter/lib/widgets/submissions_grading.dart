import 'student_form_controls.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';
import 'academic_page.dart';
import 'module_directory_row.dart';
import 'service_directory_controls.dart';
import 'eduflow_paginator.dart';
import 'eduflow_edit_guard.dart';

/// Lists the submissions for one assignment. Returns the submission chosen
/// for grading, or null if closed.
Future<Map<String, dynamic>?> showSubmissionsDialog(
  BuildContext context, {
  required String title,
  required double maxMarks,
  required List<dynamic> submissions,
  required bool canGrade,
  Future<Map<String, dynamic>?> Function(BuildContext, Map<String, dynamic>)?
      onGrade,
}) {
  var query = '';
  var page = 0;
  var pageSize = 20;
  final data = submissions
      .whereType<Map>()
      .map((s) => Map<String, dynamic>.from(s))
      .toList();
  String student(Map s) =>
      "${s['student_name'] ?? 'Student'}${s['roll_number'] != null ? ' (${s['roll_number']})' : ''}";
  dynamic mark(Map s) => s['marks_awarded'] ?? s['marks_obtained'];
  String status(Map s) =>
      mark(s) == null ? 'Not graded' : 'Graded: ${mark(s)} of $maxMarks';
  String gradeAction(Map s) => mark(s) == null ? 'Grade' : 'Change grade';
  String response(Map s) =>
      [s['content'], s['submission_text'], s['text_content']]
          .where((v) => v != null && v.toString().trim().isNotEmpty)
          .map((v) => v.toString())
          .firstOrNull ??
      'Response not included in this record. It may have been submitted offline.';
  bool eligible(Map s) =>
      canGrade &&
      s['id'] != null &&
      maxMarks.isFinite &&
      maxMarks > 0 &&
      (mark(s) != null ||
          s['submitted_at'] != null ||
          ['submitted', 'graded', 'late'].contains(s['status']) ||
          [
            s['content'],
            s['submission_text'],
            s['text_content'],
            s['attachment_url']
          ].any((v) => v != null && v.toString().trim().isNotEmpty));

  return openAcademicPage<Map<String, dynamic>>(
      context,
      (routeCtx) => StatefulBuilder(builder: (ctx, setState) {
            final shown = data
                .where((s) => [student(s), status(s)].any((v) =>
                    v.toLowerCase().contains(query.trim().toLowerCase())))
                .toList();
            final activePage = page
                .clamp(0, shown.isEmpty ? 0 : (shown.length - 1) ~/ pageSize)
                .toInt();
            final rows = shown.skip(activePage * pageSize).take(pageSize);
            Future<void> open(Map s) async {
              final picked = await openAcademicPage<bool>(
                  ctx,
                  (detailCtx) => AcademicPage(
                        title: student(s),
                        subtitle: title,
                        children: [
                          AcademicFact('Submission', response(s)),
                          AcademicFact('Grade status', status(s)),
                          AcademicFact('Feedback',
                              (s['feedback'] ?? 'Not available').toString()),
                          if (eligible(s))
                            FilledButton.icon(
                                onPressed: () async {
                                  if (onGrade == null) {
                                    Navigator.pop(detailCtx, true);
                                    return;
                                  }
                                  final result = await onGrade(
                                      detailCtx, Map<String, dynamic>.from(s));
                                  if (result != null && detailCtx.mounted) {
                                    s.addAll(result);
                                    Navigator.pop(detailCtx, false);
                                  }
                                  if (ctx.mounted) setState(() {});
                                },
                                icon: const EduFlowIcon(Icons.grade_outlined),
                                label: Text(gradeAction(s))),
                        ],
                      ));
              if (picked == true && ctx.mounted)
                Navigator.pop(routeCtx, Map<String, dynamic>.from(s));
            }

            return AcademicPage(title: title, children: [
              ServiceDirectorySearch(
                  hint: 'Search submissions…',
                  onChanged: (value) => setState(() {
                        query = value;
                        page = 0;
                      })),
              const SizedBox(height: 10),
              if (shown.isEmpty)
                Text(query.trim().isEmpty
                    ? 'No one has submitted yet.'
                    : 'No matching submissions.'),
              for (final s in rows)
                ModuleDirectoryRow(
                  title: student(s),
                  caption: status(s),
                  icon: Icons.assignment_outlined,
                  menuTooltip: 'Submission actions',
                  onOpen: () => open(s),
                  actions: [
                    if (eligible(s))
                      ModuleDirectoryAction(
                          Icons.grade_outlined, gradeAction(s), () async {
                        if (onGrade == null) {
                          Navigator.pop(routeCtx, Map<String, dynamic>.from(s));
                          return;
                        }
                        final result =
                            await onGrade(ctx, Map<String, dynamic>.from(s));
                        if (result != null && ctx.mounted)
                          setState(() => s.addAll(result));
                      }),
                  ],
                ),
              if (shown.length > 10)
                EduFlowPaginator(
                    totalItems: shown.length,
                    page: activePage,
                    pageSize: pageSize,
                    onPageChanged: (n) => setState(() => page = n),
                    onPageSizeChanged: (n) => setState(() {
                          pageSize = n;
                          page = 0;
                        })),
            ]);
          }));
}

/// Marks and feedback for one submission. Returns the request body or null.
Future<Map<String, dynamic>?> showGradeSubmissionForm(
  BuildContext context, {
  required double maxMarks,
  Map<String, dynamic>? current,
  String? assignmentTitle,
}) {
  return showEduFlowForm<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _GradeForm(
        maxMarks: maxMarks, current: current, assignmentTitle: assignmentTitle),
  );
}

class _GradeForm extends StatefulWidget {
  final double maxMarks;
  final Map<String, dynamic>? current;
  final String? assignmentTitle;
  const _GradeForm(
      {required this.maxMarks, this.current, this.assignmentTitle});

  @override
  State<_GradeForm> createState() => _GradeFormState();
}

class _GradeFormState extends State<_GradeForm> {
  final _key = GlobalKey<FormState>();
  bool _dirty = false;
  late final TextEditingController _marks = TextEditingController(
      text:
          '${widget.current?['marks_awarded'] ?? widget.current?['marks_obtained'] ?? ''}');
  late final TextEditingController _feedback =
      TextEditingController(text: '${widget.current?['feedback'] ?? ''}');

  bool get _valid {
    final n = double.tryParse(_marks.text.trim());
    return n != null &&
        n.isFinite &&
        widget.maxMarks.isFinite &&
        widget.maxMarks > 0 &&
        n >= 0 &&
        n <= widget.maxMarks;
  }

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
          subtitle: [
            widget.assignmentTitle,
            widget.current?['student_name'],
            'Out of ${widget.maxMarks} marks'
          ].where((v) => v != null && v.toString().isNotEmpty).join(' · '),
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
                    label: StudentFormLabel('Marks', required: true),
                    helperText: 'Out of ${widget.maxMarks}',
                    prefixIcon:
                        const EduFlowIcon(Icons.star_outline_rounded, size: 20),
                  ),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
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
              onPressed: !_valid
                  ? null
                  : () {
                      if (!_key.currentState!.validate()) return;
                      final fb = _feedback.text.trim();
                      Navigator.pop(context, {
                        'marks_awarded': double.parse(_marks.text.trim()),
                        if (fb.isNotEmpty) 'feedback': fb,
                      });
                    },
              child: const Row(mainAxisSize: MainAxisSize.min, children: [
                EduFlowIcon(Icons.save_outlined, size: 18),
                SizedBox(width: 8),
                Flexible(child: Text('Save grade'))
              ]),
            ),
          ],
        ));
  }
}
