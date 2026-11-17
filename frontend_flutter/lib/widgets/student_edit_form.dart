import 'package:flutter/material.dart';

/// Edit an existing student. Returns the changed values to send with PUT,
/// or null if cancelled. Status is not editable here.
Future<Map<String, dynamic>?> showStudentEditForm(
  BuildContext context, {
  required Map<String, dynamic> student,
  required List<dynamic> classes,
}) {
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _StudentEditForm(student: student, classes: classes),
  );
}

class _StudentEditForm extends StatefulWidget {
  final Map<String, dynamic> student;
  final List<dynamic> classes;
  const _StudentEditForm({required this.student, required this.classes});

  @override
  State<_StudentEditForm> createState() => _StudentEditFormState();
}

class _StudentEditFormState extends State<_StudentEditForm> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _roll;
  late final TextEditingController _phone;
  late final TextEditingController _parent;
  late final TextEditingController _parentPhone;
  int? _classId;

  String _s(String k) => (widget.student[k] ?? '').toString();

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: _s('full_name'));
    _roll = TextEditingController(text: _s('roll_number'));
    _phone = TextEditingController(text: _s('phone'));
    _parent = TextEditingController(text: _s('parent_name'));
    _parentPhone = TextEditingController(text: _s('parent_phone'));
    final id = widget.student['class_id'];
    _classId = widget.classes.any((c) => c['id'] == id) ? id as int? : null;
  }

  @override
  void dispose() {
    for (final c in [_name, _roll, _phone, _parent, _parentPhone]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit student'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _key,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: 'Full name'),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? 'Enter the full name'
                      : null,
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<int>(
                  value: _classId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Class'),
                  items: widget.classes
                      .map((c) => DropdownMenuItem<int>(
                          value: c['id'] as int,
                          child: Text('${c['name']} - ${c['section']}', overflow: TextOverflow.ellipsis)))
                      .toList(),
                  onChanged: (v) => setState(() => _classId = v),
                ),
                const SizedBox(height: 14),
                TextFormField(
                    controller: _roll,
                    decoration:
                        const InputDecoration(labelText: 'Roll number')),
                const SizedBox(height: 14),
                TextFormField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Phone')),
                const SizedBox(height: 14),
                TextFormField(
                    controller: _parent,
                    decoration:
                        const InputDecoration(labelText: 'Parent name')),
                const SizedBox(height: 14),
                TextFormField(
                    controller: _parentPhone,
                    keyboardType: TextInputType.phone,
                    decoration:
                        const InputDecoration(labelText: 'Parent phone')),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(
          onPressed: () {
            if (!_key.currentState!.validate()) return;
            Navigator.pop(context, {
              'full_name': _name.text.trim(),
              if (_classId != null) 'class_id': _classId,
              'roll_number': _roll.text.trim(),
              'phone': _phone.text.trim(),
              'parent_name': _parent.text.trim(),
              'parent_phone': _parentPhone.text.trim(),
            });
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
