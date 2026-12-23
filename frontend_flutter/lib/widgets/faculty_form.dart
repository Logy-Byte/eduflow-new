import 'package:flutter/material.dart';
import '../core/friendly_error.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';
import 'student_form_controls.dart';

/// No default password. Optional callback performs the existing authorized API
/// mutation while the sheet stays open; null retains return-values-only mode.
Future<Map<String, dynamic>?> showFacultyForm(BuildContext context,
    {Future<void> Function(Map<String, dynamic>)? onSubmit}) {
  return showEduFlowPage<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _FacultyForm(onSubmit: onSubmit),
  );
}

class _FacultyForm extends StatefulWidget {
  final Future<void> Function(Map<String, dynamic>)? onSubmit;
  const _FacultyForm({this.onSubmit});
  @override
  State<_FacultyForm> createState() => _FacultyFormState();
}

class _FacultyFormState extends State<_FacultyForm> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _phone = TextEditingController();
  final _code = TextEditingController();
  final _qualification = TextEditingController();
  final _designation = TextEditingController();
  bool _hide = true, _hideConfirm = true, _saving = false;
  String? _error;
  String? _nameError(String v) =>
      eduRequiredTextError(v, 'Enter the full name') ??
      (v.trim().length > 255 ? 'Use at most 255 characters' : null);
  String? _emailError(String v) => studentEmailError(v, required: true);
  String? _passwordError(String v) => v.length < 8
      ? 'Use at least 8 characters'
      : v.length > 128
          ? 'Use at most 128 characters'
          : null;
  String? _confirmError(String v) =>
      v.isEmpty || v != _password.text ? 'Passwords must match' : null;
  bool get _valid =>
      _nameError(_name.text) == null &&
      _emailError(_email.text) == null &&
      _passwordError(_password.text) == null &&
      _confirmError(_confirm.text) == null;
  @override
  void dispose() {
    for (final c in [
      _name,
      _email,
      _password,
      _confirm,
      _phone,
      _code,
      _qualification,
      _designation
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _dirty => [
        _name,
        _email,
        _password,
        _confirm,
        _phone,
        _code,
        _qualification,
        _designation
      ].any((c) => c.text.isNotEmpty);

  void _close() {
    if (!_saving) Navigator.of(context).maybePop();
  }

  Future<void> _save() async {
    if (_saving || !_valid) return;
    String? opt(TextEditingController c) =>
        c.text.trim().isEmpty ? null : c.text.trim();
    final values = <String, dynamic>{
      'full_name': _name.text.trim(),
      'email': _email.text.trim(),
      'password': _password.text,
      if (opt(_phone) != null) 'phone': opt(_phone),
      if (opt(_code) != null) 'employee_code': opt(_code),
      if (opt(_qualification) != null) 'qualification': opt(_qualification),
      if (opt(_designation) != null) 'designation': opt(_designation),
    };
    if (widget.onSubmit == null) {
      Navigator.pop(context, values);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSubmit!(values);
      if (mounted) Navigator.pop(context, values);
    } catch (e) {
      if (mounted)
        setState(() {
          _saving = false;
          _error = friendlyError(e);
        });
    }
  }

  EduValidatedField _field(TextEditingController c, String label, IconData icon,
          {bool required = false,
          String? glyphName,
          TextInputType? keyboard,
          String? Function(String)? validate,
          String? helper,
          bool obscure = false,
          Widget? suffix,
          TextCapitalization capitalization = TextCapitalization.none}) =>
      EduValidatedField(
          controller: c,
          label: label,
          icon: icon,
          glyphName: glyphName,
          required: required,
          enabled: !_saving,
          keyboardType: keyboard,
          validate: validate,
          helperText: helper,
          obscure: obscure,
          suffix: suffix,
          capitalization: capitalization,
          onChanged: () => setState(() {}));
  @override
  Widget build(BuildContext context) => EduFlowDirtyGuard(
      dirty: _dirty,
      saving: _saving,
      child: EduFlowFormSheet(
        title: 'Add faculty',
        icon: Icons.badge_rounded,
        error: _error,
        onClose: _close,
        body: Column(mainAxisSize: MainAxisSize.min, children: [
          _field(_name, 'Full name', Icons.person_outline_rounded,
              glyphName: 'Teaching',
              required: true,
              validate: _nameError,
              capitalization: TextCapitalization.words),
          const SizedBox(height: 14),
          _field(_email, 'Email', Icons.mail_outline_rounded,
              glyphName: 'FacultyEmail',
              required: true,
              keyboard: TextInputType.emailAddress,
              validate: _emailError,
              helper: 'Required for faculty login. Format check only.'),
          const SizedBox(height: 14),
          _field(_password, 'First password', Icons.lock_outline_rounded,
              glyphName: 'FacultyLock',
              required: true,
              validate: _passwordError,
              helper: '8–128 characters',
              obscure: _hide,
              suffix: StudentPasswordEye(
                  hidden: _hide,
                  enabled: !_saving,
                  toggle: () => setState(() => _hide = !_hide))),
          const SizedBox(height: 14),
          _field(_confirm, 'Confirm first password', Icons.lock_reset_rounded,
              required: true,
              validate: _confirmError,
              obscure: _hideConfirm,
              suffix: StudentPasswordEye(
                  hidden: _hideConfirm,
                  enabled: !_saving,
                  toggle: () => setState(() => _hideConfirm = !_hideConfirm))),
          const SizedBox(height: 14),
          _field(_phone, 'Phone', Icons.phone_outlined,
              glyphName: 'FacultyPhone', keyboard: TextInputType.phone),
          const SizedBox(height: 14),
          _field(_code, 'Employee code', Icons.tag_rounded),
          const SizedBox(height: 14),
          _field(_qualification, 'Qualification', Icons.school_outlined),
          const SizedBox(height: 14),
          _field(_designation, 'Designation', Icons.work_outline_rounded),
        ]),
        actions: [
          TextButton(
              onPressed: _saving ? null : _close, child: const Text('Cancel')),
          const SizedBox(width: 8),
          FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: _saving || !_valid ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Add')),
        ],
      ));
}
