import 'package:flutter/material.dart';

/// Add a faculty member. The admin types the first password; there is no
/// default. Returns the values to send, or null if cancelled.
Future<Map<String, dynamic>?> showFacultyForm(BuildContext context) {
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => const _FacultyForm(),
  );
}

class _FacultyForm extends StatefulWidget {
  const _FacultyForm();

  @override
  State<_FacultyForm> createState() => _FacultyFormState();
}

class _FacultyFormState extends State<_FacultyForm> {
  final _key = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _qualification = TextEditingController();
  final _designation = TextEditingController();
  bool _hide = true;

  @override
  void dispose() {
    for (final c in [
      _name, _email, _password, _phone, _code, _qualification, _designation
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add faculty'),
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
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email'),
                  validator: (v) {
                    final t = (v ?? '').trim();
                    final ok = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t);
                    return ok ? null : 'Enter a valid email';
                  },
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _password,
                  obscureText: _hide,
                  decoration: InputDecoration(
                    labelText: 'First password',
                    helperText: 'At least 8 characters',
                    suffixIcon: IconButton(
                      tooltip: _hide ? 'Show' : 'Hide',
                      icon: Icon(
                          _hide ? Icons.visibility : Icons.visibility_off),
                      onPressed: () => setState(() => _hide = !_hide),
                    ),
                  ),
                  validator: (v) => (v == null || v.length < 8)
                      ? 'Use at least 8 characters'
                      : null,
                ),
                const SizedBox(height: 14),
                TextFormField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    decoration:
                        const InputDecoration(labelText: 'Phone')),
                const SizedBox(height: 14),
                TextFormField(
                    controller: _code,
                    decoration: const InputDecoration(
                        labelText: 'Employee code')),
                const SizedBox(height: 14),
                TextFormField(
                    controller: _qualification,
                    decoration: const InputDecoration(
                        labelText: 'Qualification')),
                const SizedBox(height: 14),
                TextFormField(
                    controller: _designation,
                    decoration: const InputDecoration(
                        labelText: 'Designation')),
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
            String? opt(TextEditingController c) =>
                c.text.trim().isEmpty ? null : c.text.trim();
            Navigator.pop(context, {
              'full_name': _name.text.trim(),
              'email': _email.text.trim(),
              'password': _password.text,
              if (opt(_phone) != null) 'phone': opt(_phone),
              if (opt(_code) != null) 'employee_code': opt(_code),
              if (opt(_qualification) != null)
                'qualification': opt(_qualification),
              if (opt(_designation) != null) 'designation': opt(_designation),
            });
          },
          child: const Text('Add'),
        ),
      ],
    );
  }
}
