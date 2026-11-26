import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';

/// Add a faculty member. The admin types the first password; there is no
/// default. Returns the values to send, or null if cancelled.
Future<Map<String, dynamic>?> showFacultyForm(BuildContext context) {
  return showEduFlowModal<Map<String, dynamic>>(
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
    return EduFlowFormSheet(
      title: 'Add faculty',
      subtitle: 'Create a new faculty profile and set initial login password',
      icon: Icons.badge_rounded,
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
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Email',
                prefixIcon: Icon(Icons.mail_outline_rounded, size: 20),
              ),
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
                prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
                suffixIcon: IconButton(
                  tooltip: _hide ? 'Show' : 'Hide',
                  icon: Icon(
                      _hide ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                      size: 20),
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
              decoration: const InputDecoration(
                labelText: 'Phone',
                prefixIcon: Icon(Icons.phone_outlined, size: 20),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _code,
              decoration: const InputDecoration(
                labelText: 'Employee code',
                prefixIcon: Icon(Icons.tag_rounded, size: 20),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _qualification,
              decoration: const InputDecoration(
                labelText: 'Qualification',
                prefixIcon: Icon(Icons.school_outlined, size: 20),
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: _designation,
              decoration: const InputDecoration(
                labelText: 'Designation',
                prefixIcon: Icon(Icons.work_outline_rounded, size: 20),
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
