import 'package:flutter/material.dart';

/// Edit an existing faculty member. Returns the values to send with PUT,
/// or null if cancelled. Email and password are not editable here.
Future<Map<String, dynamic>?> showFacultyEditForm(
  BuildContext context, {
  required Map<String, dynamic> teacher,
}) {
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _FacultyEditForm(teacher: teacher),
  );
}

class _FacultyEditForm extends StatefulWidget {
  final Map<String, dynamic> teacher;
  const _FacultyEditForm({required this.teacher});

  @override
  State<_FacultyEditForm> createState() => _FacultyEditFormState();
}

class _FacultyEditFormState extends State<_FacultyEditForm> {
  final _key = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _designation;
  late final TextEditingController _code;
  late final TextEditingController _qualification;
  late final TextEditingController _specialization;

  String _s(String k) => (widget.teacher[k] ?? '').toString();

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: _s('full_name'));
    _phone = TextEditingController(text: _s('phone'));
    _designation = TextEditingController(text: _s('designation'));
    _code = TextEditingController(text: _s('employee_code'));
    _qualification = TextEditingController(text: _s('qualification'));
    _specialization = TextEditingController(text: _s('specialization'));
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _phone,
      _designation,
      _code,
      _qualification,
      _specialization
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit faculty'),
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
                TextFormField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Phone')),
                const SizedBox(height: 14),
                TextFormField(
                    controller: _designation,
                    decoration: const InputDecoration(labelText: 'Designation')),
                const SizedBox(height: 14),
                TextFormField(
                    controller: _code,
                    decoration:
                        const InputDecoration(labelText: 'Employee code')),
                const SizedBox(height: 14),
                TextFormField(
                    controller: _qualification,
                    decoration:
                        const InputDecoration(labelText: 'Qualification')),
                const SizedBox(height: 14),
                TextFormField(
                    controller: _specialization,
                    decoration:
                        const InputDecoration(labelText: 'Specialization')),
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
              'phone': _phone.text.trim(),
              'designation': _designation.text.trim(),
              'employee_code': _code.text.trim(),
              'qualification': _qualification.text.trim(),
              'specialization': _specialization.text.trim(),
            });
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
