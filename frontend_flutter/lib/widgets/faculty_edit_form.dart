import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';
import 'student_form_controls.dart';
import 'faculty_form.dart';
import 'eduflow_icon.dart';
import '../core/friendly_error.dart';

/// Edit an existing faculty member. Returns the values to send with PUT,
/// or null if cancelled. Email and password are not editable here.
Future<Map<String, dynamic>?> showFacultyEditForm(
  BuildContext context, {
  required Map<String, dynamic> teacher,
  Future<void> Function(Map<String, dynamic>)? onSubmit,
  Future<FacultyReferenceChoices>? references,
  FacultyReferenceChoices fallback = const FacultyReferenceChoices(),
}) {
  return showEduFlowForm<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _FacultyEditForm(
        teacher: teacher,
        onSubmit: onSubmit,
        references: references,
        fallback: fallback),
  );
}

class _FacultyEditForm extends StatefulWidget {
  final Map<String, dynamic> teacher;
  final Future<void> Function(Map<String, dynamic>)? onSubmit;
  final Future<FacultyReferenceChoices>? references;
  final FacultyReferenceChoices fallback;
  const _FacultyEditForm(
      {required this.teacher,
      this.onSubmit,
      this.references,
      required this.fallback});

  @override
  State<_FacultyEditForm> createState() => _FacultyEditFormState();
}

class _FacultyEditFormState extends State<_FacultyEditForm> {
  bool _saving = false;
  String? _error;
  String? _nameError(String v) =>
      eduRequiredTextError(v, 'Enter the full name') ??
      (v.trim().length > 255 ? 'Use at most 255 characters' : null);
  String? _hoursError(String v) => v == _s('max_weekly_hours')
      ? null
      : (v.trim().isEmpty && _s('max_weekly_hours').isNotEmpty
          ? 'Enter a value; the existing setting cannot be cleared'
          : facultyHoursError(v));
  String? _rateError(String v) => v == _s('hourly_rate')
      ? null
      : (v.trim().isEmpty && _s('hourly_rate').isNotEmpty
          ? 'Enter a value; the existing setting cannot be cleared'
          : facultyRateError(v));
  bool get _valid =>
      _nameError(_name.text) == null &&
      _hoursError(_hours.text) == null &&
      _rateError(_rate.text) == null;
  late final TextEditingController _name;
  late final TextEditingController _phone;
  late final TextEditingController _designation;
  late final TextEditingController _code;
  late final TextEditingController _qualification;
  late final TextEditingController _specialization, _hours, _rate;
  int? _department, _shift;
  String? _employment;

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
    _hours = TextEditingController(text: _s('max_weekly_hours'));
    _rate = TextEditingController(text: _s('hourly_rate'));
    _department = facultyReferenceId(widget.teacher['department_id']);
    _shift = facultyReferenceId(widget.teacher['shift_id']);
    _employment = _s('employment_type').isEmpty ? null : _s('employment_type');
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _phone,
      _designation,
      _code,
      _qualification,
      _specialization,
      _hours,
      _rate
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _dirty =>
      _name.text != _s('full_name') ||
      _phone.text != _s('phone') ||
      _designation.text != _s('designation') ||
      _code.text != _s('employee_code') ||
      _qualification.text != _s('qualification') ||
      _specialization.text != _s('specialization') ||
      _department != facultyReferenceId(widget.teacher['department_id']) ||
      _shift != facultyReferenceId(widget.teacher['shift_id']) ||
      (_employment ?? '') != _s('employment_type') ||
      _hours.text != _s('max_weekly_hours') ||
      _rate.text != _s('hourly_rate');

  void _close() {
    if (!_saving) Navigator.of(context).maybePop();
  }

  Future<void> _save() async {
    if (_saving || !_valid) return;
    final values = <String, dynamic>{
      'full_name': _name.text.trim(),
      'phone': _phone.text.trim(),
      'designation': _designation.text.trim(),
      'employee_code': _code.text.trim(),
      'qualification': _qualification.text.trim(),
      'specialization': _specialization.text.trim(),
      if (_department != null &&
          _department != facultyReferenceId(widget.teacher['department_id']))
        'department_id': _department,
      if (_shift != null &&
          _shift != facultyReferenceId(widget.teacher['shift_id']))
        'shift_id': _shift,
      if (_employment != null && _employment != _s('employment_type'))
        'employment_type': _employment,
      if (_hours.text.trim().isNotEmpty &&
          _hours.text != _s('max_weekly_hours'))
        'max_weekly_hours': double.parse(_hours.text.trim()),
      if (_rate.text.trim().isNotEmpty && _rate.text != _s('hourly_rate'))
        'hourly_rate': double.parse(_rate.text.trim()),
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
          capitalization: capitalization,
          onChanged: () => setState(() {}));

  @override
  Widget build(BuildContext context) => EduFlowDirtyGuard(
      dirty: _dirty,
      saving: _saving,
      child: EduFlowFormSheet(
        title: 'Edit faculty',
        icon: Icons.edit_rounded,
        error: _error,
        onClose: _close,
        body: Column(mainAxisSize: MainAxisSize.min, children: [
          _field(_name, 'Full name', Icons.person_outline_rounded,
              glyphName: 'Teaching',
              required: true,
              validate: _nameError,
              capitalization: TextCapitalization.words),
          const SizedBox(height: 14),
          _field(_phone, 'Phone', Icons.phone_outlined,
              glyphName: 'FacultyPhone', keyboard: TextInputType.phone),
          const SizedBox(height: 14),
          _field(_designation, 'Designation', Icons.work_outline_rounded),
          const SizedBox(height: 14),
          _field(_code, 'Employee code', Icons.tag_rounded),
          const SizedBox(height: 14),
          _field(_qualification, 'Qualification', Icons.school_outlined),
          const SizedBox(height: 14),
          _field(
              _specialization, 'Specialization', Icons.auto_stories_outlined),
          const SizedBox(height: 14),
          FacultyReferenceFields(
              references: widget.references,
              fallback: widget.fallback,
              department: _department,
              shift: _shift,
              employmentType: _employment,
              enabled: !_saving,
              editing: true,
              allowEmptyDepartment:
                  facultyReferenceId(widget.teacher['department_id']) == null,
              allowEmptyShift:
                  facultyReferenceId(widget.teacher['shift_id']) == null,
              allowEmptyEmployment: _s('employment_type').isEmpty,
              onDepartment: (v) => setState(() => _department = v),
              onShift: (v) => setState(() => _shift = v),
              onEmployment: (v) => setState(() => _employment = v)),
          const SizedBox(height: 14),
          _field(_hours, 'Maximum weekly hours', Icons.access_time_outlined,
              keyboard: const TextInputType.numberWithOptions(decimal: true),
              validate: _hoursError),
          const SizedBox(height: 14),
          _field(_rate, 'Hourly rate', Icons.payments_outlined,
              keyboard: const TextInputType.numberWithOptions(decimal: true),
              validate: _rateError),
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
                  : const Row(mainAxisSize: MainAxisSize.min, children: [
                      EduFlowIcon(Icons.save_outlined, size: 18),
                      SizedBox(width: 8),
                      Text('Save')
                    ])),
        ],
      ));
}
