import 'package:flutter/material.dart';

/// Asks the user to confirm a delete. Returns true only when they confirm.
Future<bool> confirmDelete(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Delete',
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Add or edit a class. Pass [initial] to edit. Returns the values to send, or null if cancelled.
Future<Map<String, dynamic>?> showClassForm(BuildContext context, {Map<String, dynamic>? initial}) {
  return showDialog<Map<String, dynamic>>(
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
  late final TextEditingController _name = TextEditingController(text: widget.initial?['name']?.toString() ?? '');
  late final TextEditingController _section = TextEditingController(text: widget.initial?['section']?.toString() ?? 'A');
  late final TextEditingController _capacity = TextEditingController(text: widget.initial?['capacity']?.toString() ?? '45');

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
    return AlertDialog(
      title: Text(editing ? 'Edit class' : 'Add class'),
      content: Form(
        key: _key,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Class name'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter a class name' : null,
              ),
              TextFormField(
                controller: _section,
                decoration: const InputDecoration(labelText: 'Section'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter a section' : null,
              ),
              TextFormField(
                controller: _capacity,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Capacity'),
                validator: (v) {
                  final n = int.tryParse((v ?? '').trim());
                  return (n == null || n < 1 || n > 1000) ? 'Enter a number from 1 to 1000' : null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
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
    );
  }
}

/// Add or edit a subject. [classes] are the choices for the class dropdown.
Future<Map<String, dynamic>?> showSubjectForm(
  BuildContext context, {
  Map<String, dynamic>? initial,
  List<dynamic> classes = const [],
}) {
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _SubjectForm(initial: initial, classes: classes),
  );
}

class _SubjectForm extends StatefulWidget {
  final Map<String, dynamic>? initial;
  final List<dynamic> classes;
  const _SubjectForm({this.initial, required this.classes});

  @override
  State<_SubjectForm> createState() => _SubjectFormState();
}

class _SubjectFormState extends State<_SubjectForm> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(text: widget.initial?['name']?.toString() ?? '');
  late final TextEditingController _code = TextEditingController(text: widget.initial?['code']?.toString() ?? '');
  late final TextEditingController _credits = TextEditingController(text: widget.initial?['credits']?.toString() ?? '1');
  late final TextEditingController _syllabus =
      TextEditingController(text: widget.initial?['syllabus_description']?.toString() ?? '');
  int? _classId;

  @override
  void initState() {
    super.initState();
    final id = widget.initial?['class_id'];
    if (id is int && widget.classes.any((c) => c['id'] == id)) _classId = id;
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
    return AlertDialog(
      title: Text(editing ? 'Edit subject' : 'Add subject'),
      content: Form(
        key: _key,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'Subject name'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter a subject name' : null,
              ),
              TextFormField(controller: _code, decoration: const InputDecoration(labelText: 'Code (optional)')),
              TextFormField(
                controller: _credits,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Credits'),
                validator: (v) {
                  final n = double.tryParse((v ?? '').trim());
                  return (n == null || n < 0 || n > 100) ? 'Enter a number from 0 to 100' : null;
                },
              ),
              DropdownButtonFormField<int?>(
                value: _classId,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Class (optional)'),
                items: [
                  const DropdownMenuItem<int?>(value: null, child: Text('No class')),
                  for (final c in widget.classes)
                    DropdownMenuItem<int?>(value: c['id'] as int, child: Text('${c['name']} - ${c['section']}')),
                ],
                onChanged: (v) => setState(() => _classId = v),
              ),
              TextFormField(
                controller: _syllabus,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Syllabus (optional)'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (!_key.currentState!.validate()) return;
            Navigator.pop(context, {
              'name': _name.text.trim(),
              'code': _code.text.trim().isEmpty ? null : _code.text.trim(),
              'credits': double.parse(_credits.text.trim()),
              'class_id': _classId,
              'syllabus_description': _syllabus.text.trim().isEmpty ? null : _syllabus.text.trim(),
            });
          },
          child: Text(editing ? 'Save' : 'Add'),
        ),
      ],
    );
  }
}
