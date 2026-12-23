import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'eduflow_toast.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';

/// Asks the user to confirm a delete. Returns true only when they confirm.
Future<bool> confirmDelete(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Delete',
}) async {
  final theme = Theme.of(context);
  final isDark = theme.brightness == Brightness.dark;

  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      title: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: Colors.red.withOpacity(isDark ? 0.2 : 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: EduFlowIcon(Icons.delete_outline_rounded,
                color: Colors.red.shade700, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
              child: Text(title,
                  style: const TextStyle(
                      fontWeight: FontWeight.bold, fontSize: 18))),
        ],
      ),
      content: Text(
        message,
        style: TextStyle(
          color: theme.colorScheme.onSurface.withOpacity(0.75),
          height: 1.4,
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Cancel'),
        ),
        const SizedBox(width: 6),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Colors.red.shade700,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Add or edit a class. Pass [initial] to edit. Returns the values to send, or null if cancelled.
Future<Map<String, dynamic>?> showClassForm(BuildContext context,
    {Map<String, dynamic>? initial}) {
  return showEduFlowPage<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _ClassForm(initial: initial),
  );
}

class _ClassForm extends StatefulWidget {
  final Map<String, dynamic>? initial;
  const _ClassForm({this.initial});

  @override
  State<_ClassForm> createState() => _ClassFormState();
}

class _ClassFormState extends State<_ClassForm> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController _name =
      TextEditingController(text: widget.initial?['name']?.toString() ?? '');
  late final TextEditingController _section = TextEditingController(
      text: widget.initial?['section']?.toString() ?? 'A');
  late final TextEditingController _capacity = TextEditingController(
      text: widget.initial?['capacity']?.toString() ?? '45');

  bool get _dirty =>
      _name.text != (widget.initial?['name']?.toString() ?? '') ||
      _section.text != (widget.initial?['section']?.toString() ?? 'A') ||
      _capacity.text != (widget.initial?['capacity']?.toString() ?? '45');

  @override
  void dispose() {
    _name.dispose();
    _section.dispose();
    _capacity.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    return EduFlowDirtyGuard(
        dirty: _dirty,
        child: EduFlowFormSheet(
          onClose: () => Navigator.of(context).maybePop(),
          title: editing ? 'Edit class' : 'Add class',
          subtitle:
              'Configure class grade, section, and maximum student intake',
          icon: Icons.school_rounded,
          body: Form(
            key: _key,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _name,
                  onChanged: (_) => setState(() {}),
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Class name',
                    hintText: 'e.g. Grade 10 or Class 5',
                    prefixIcon: EduFlowIcon(Icons.class_outlined, size: 20),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Enter a class name'
                      : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _section,
                  onChanged: (_) => setState(() {}),
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Section',
                    hintText: 'e.g. A, B, or C',
                    prefixIcon: EduFlowIcon(Icons.grid_view_rounded, size: 20),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Enter a section'
                      : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _capacity,
                  onChanged: (_) => setState(() {}),
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Capacity',
                    hintText: 'Max students (e.g. 45)',
                    prefixIcon: EduFlowIcon(Icons.groups_outlined, size: 20),
                  ),
                  validator: (v) {
                    final n = int.tryParse((v ?? '').trim());
                    return (n == null || n < 1 || n > 1000)
                        ? 'Enter a number from 1 to 1000'
                        : null;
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
                  'name': _name.text.trim(),
                  'section': _section.text.trim(),
                  'capacity': int.parse(_capacity.text.trim()),
                });
              },
              child: Text(editing ? 'Save' : 'Add'),
            ),
          ],
        ));
  }
}

/// Add or edit a subject. [classes] are the class rows (grade name plus section).
/// When adding, pick a grade, then the sections; the result carries `class_ids` and the screen adds the subject once per section.
/// [teachers] are the choices for the teacher dropdown: maps with `user_id` and `full_name`.
Future<Map<String, dynamic>?> showSubjectForm(
  BuildContext context, {
  Map<String, dynamic>? initial,
  List<dynamic> classes = const [],
  List<dynamic> teachers = const [],
}) {
  return showEduFlowPage<Map<String, dynamic>>(
    context: context,
    builder: (ctx) =>
        _SubjectForm(initial: initial, classes: classes, teachers: teachers),
  );
}

class _SubjectForm extends StatefulWidget {
  final Map<String, dynamic>? initial;
  final List<dynamic> classes;
  final List<dynamic> teachers;
  const _SubjectForm(
      {this.initial, required this.classes, this.teachers = const []});

  @override
  State<_SubjectForm> createState() => _SubjectFormState();
}

class _SubjectFormState extends State<_SubjectForm> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController _name =
      TextEditingController(text: widget.initial?['name']?.toString() ?? '');
  late final TextEditingController _code =
      TextEditingController(text: widget.initial?['code']?.toString() ?? '');
  late final TextEditingController _credits = TextEditingController(
      text: widget.initial?['credits']?.toString() ?? '1');
  late final TextEditingController _syllabus = TextEditingController(
      text: widget.initial?['syllabus_description']?.toString() ?? '');
  int? _classId;
  int? _teacherId;
  String? _grade;
  Set<int> _sectionIds = {};

  bool get _dirty =>
      _name.text != (widget.initial?['name']?.toString() ?? '') ||
      _code.text != (widget.initial?['code']?.toString() ?? '') ||
      _credits.text != (widget.initial?['credits']?.toString() ?? '1') ||
      _syllabus.text !=
          (widget.initial?['syllabus_description']?.toString() ?? '') ||
      _classId != widget.initial?['class_id'] ||
      _teacherId != widget.initial?['teacher_id'] ||
      _grade != null ||
      _sectionIds.isNotEmpty;

  List<String> get _grades {
    final out = <String>[];
    for (final c in widget.classes) {
      final n = '${c['name']}';
      if (!out.contains(n)) out.add(n);
    }
    return out;
  }

  List<Map<String, dynamic>> _sectionsOf(String? grade) => [
        for (final c in widget.classes)
          if ('${c['name']}' == grade) c as Map<String, dynamic>
      ];

  @override
  void initState() {
    super.initState();
    final id = widget.initial?['class_id'];
    if (id is int) _classId = id;
    final tid = widget.initial?['teacher_id'];
    if (tid is int) _teacherId = tid;
  }

  @override
  void dispose() {
    _name.dispose();
    _code.dispose();
    _credits.dispose();
    _syllabus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.initial != null;
    return EduFlowDirtyGuard(
        dirty: _dirty,
        child: EduFlowFormSheet(
          onClose: () => Navigator.of(context).maybePop(),
          title: editing ? 'Edit subject' : 'Add subject',
          subtitle: 'Define subject curriculum, credits, and assigned teacher',
          icon: Icons.menu_book_rounded,
          body: Form(
            key: _key,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextFormField(
                  controller: _name,
                  onChanged: (_) => setState(() {}),
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Subject name',
                    hintText: 'e.g. Mathematics or Physics',
                    prefixIcon: EduFlowIcon(Icons.book_outlined, size: 20),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Enter a subject name'
                      : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _code,
                  onChanged: (_) => setState(() {}),
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Code (optional)',
                    hintText: 'e.g. MATH-101',
                    prefixIcon: EduFlowIcon(Icons.tag_rounded, size: 20),
                  ),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _credits,
                  onChanged: (_) => setState(() {}),
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Credits',
                    hintText: 'e.g. 1.0 or 3.0',
                    prefixIcon: EduFlowIcon(Icons.grade_outlined, size: 20),
                  ),
                  validator: (v) {
                    final n = double.tryParse((v ?? '').trim());
                    return (n == null || n < 0 || n > 100)
                        ? 'Enter a number from 0 to 100'
                        : null;
                  },
                ),
                if (editing) ...[
                  const SizedBox(height: 14),
                  EduFlowSearchSelect<int?>(
                    value: _classId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Class (optional)',
                      prefixIcon: EduFlowIcon(Icons.school_outlined, size: 20),
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                          value: null, child: Text('No class')),
                      for (final c in widget.classes)
                        DropdownMenuItem<int?>(
                            value: c['id'] as int,
                            child: Text('${c['name']} - ${c['section']}',
                                overflow: TextOverflow.ellipsis)),
                      if (_classId != null &&
                          !widget.classes.any((c) => c['id'] == _classId))
                        DropdownMenuItem<int?>(
                            value: _classId,
                            child: Text(
                                '${widget.initial?['class_name'] ?? 'Current class'}',
                                overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (v) => setState(() => _classId = v),
                  ),
                ],
                if (!editing) ...[
                  const SizedBox(height: 14),
                  EduFlowSearchSelect<String?>(
                    value: _grade,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Grade / class (optional)',
                      prefixIcon: EduFlowIcon(Icons.school_outlined, size: 20),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                          value: null, child: Text('No class')),
                      for (final g in _grades)
                        DropdownMenuItem<String?>(value: g, child: Text(g)),
                    ],
                    onChanged: (v) => setState(() {
                      _grade = v;
                      // Start with every section of the grade selected.
                      _sectionIds = {
                        for (final c in _sectionsOf(v)) c['id'] as int
                      };
                    }),
                  ),
                  if (_grade != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            children: [
                              for (final c in _sectionsOf(_grade))
                                FilterChip(
                                  label: Text('Section ${c['section']}'),
                                  selected: _sectionIds.contains(c['id']),
                                  onSelected: (on) => setState(() {
                                    if (on) {
                                      _sectionIds.add(c['id'] as int);
                                    } else {
                                      _sectionIds.remove(c['id']);
                                    }
                                  }),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            _sectionIds.isEmpty
                                ? 'Select at least one section.'
                                : 'Will be added to ${_sectionIds.length} of ${_sectionsOf(_grade).length} '
                                    'section(s) of $_grade. Tap a section to include or skip it.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                ],
                const SizedBox(height: 14),
                EduFlowSearchSelect<int?>(
                  value: _teacherId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Teacher (optional)',
                    prefixIcon:
                        EduFlowIcon(Icons.person_outline_rounded, size: 20),
                  ),
                  items: [
                    const DropdownMenuItem<int?>(
                        value: null, child: Text('No teacher')),
                    for (final t in widget.teachers)
                      DropdownMenuItem<int?>(
                          value: t['user_id'] as int,
                          child: Text('${t['full_name']}')),
                    // Keep the current teacher selectable when the teacher list did not load or does not include them.
                    if (_teacherId != null &&
                        !widget.teachers.any((t) => t['user_id'] == _teacherId))
                      DropdownMenuItem<int?>(
                          value: _teacherId,
                          child: Text(
                              '${widget.initial?['teacher_name'] ?? 'Current teacher'}')),
                  ],
                  onChanged: (v) => setState(() => _teacherId = v),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _syllabus,
                  onChanged: (_) => setState(() {}),
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Syllabus (optional)',
                    prefixIcon:
                        EduFlowIcon(Icons.description_outlined, size: 20),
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
                if (!editing && _grade != null && _sectionIds.isEmpty) {
                  EduFlowToast.showWarning(
                      context, 'Select at least one section');
                  return;
                }
                final ids = [
                  for (final c in _sectionsOf(_grade))
                    if (_sectionIds.contains(c['id'])) c['id'] as int
                ];
                Navigator.pop(context, {
                  if (!editing && _grade != null) 'class_ids': ids,
                  'name': _name.text.trim(),
                  'code': _code.text.trim().isEmpty ? null : _code.text.trim(),
                  'credits': double.parse(_credits.text.trim()),
                  'class_id':
                      editing ? _classId : (ids.length == 1 ? ids.first : null),
                  'teacher_id': _teacherId,
                  'syllabus_description': _syllabus.text.trim().isEmpty
                      ? null
                      : _syllabus.text.trim(),
                });
              },
              child: Text(editing ? 'Save' : 'Add'),
            ),
          ],
        ));
  }
}
