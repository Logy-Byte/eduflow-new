import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';

/// Edit an existing student. Returns the changed values to send with PUT,
/// or null if cancelled. Status is not editable here.
Future<Map<String, dynamic>?> showStudentEditForm(
  BuildContext context, {
  required Map<String, dynamic> student,
  required List<dynamic> classes,
}) {
  return showEduFlowModal<Map<String, dynamic>>(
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
  late final TextEditingController _parentEmail;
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
    _parentEmail = TextEditingController(text: _s('parent_email'));
    final id = widget.student['class_id'];
    _classId = widget.classes.any((c) => c['id'] == id) ? id as int? : null;
  }

  @override
  void dispose() {
    for (final c in [_name, _roll, _phone, _parent, _parentPhone, _parentEmail]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return EduFlowFormSheet(
      title: 'Edit student',
      subtitle: 'Update student academic and contact records',
      icon: Icons.person_rounded,
      body: Form(
        key: _key,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Full name',
                prefixIcon: Icon(Icons.person_outline_rounded, size: 20),
              ),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Enter the full name'
                  : null,
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<int>(
              value: _classId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Class',
                prefixIcon: Icon(Icons.school_outlined, size: 20),
              ),
              items: widget.classes
                  .map((c) => DropdownMenuItem<int>(
                      value: c['id'] as int,
                      child: Text('${c['name']} - ${c['section']}',
                          overflow: TextOverflow.ellipsis)))
                  .toList(),
              onChanged: (v) => setState(() => _classId = v),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _roll,
              decoration: const InputDecoration(
                labelText: 'Roll number',
                prefixIcon: Icon(Icons.badge_outlined, size: 20),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Phone',
                prefixIcon: Icon(Icons.phone_outlined, size: 20),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _parent,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Parent name',
                prefixIcon: Icon(Icons.family_restroom_outlined, size: 20),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _parentPhone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Parent phone',
                prefixIcon: Icon(Icons.phone_outlined, size: 20),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _parentEmail,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Parent email (links parent login)',
                prefixIcon: Icon(Icons.alternate_email_rounded, size: 20),
              ),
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
              'full_name': _name.text.trim(),
              if (_classId != null) 'class_id': _classId,
              'roll_number': _roll.text.trim(),
              'phone': _phone.text.trim(),
              'parent_name': _parent.text.trim(),
              'parent_phone': _parentPhone.text.trim(),
              if (_parentEmail.text.trim().isNotEmpty)
                'parent_email': _parentEmail.text.trim(),
            });
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
