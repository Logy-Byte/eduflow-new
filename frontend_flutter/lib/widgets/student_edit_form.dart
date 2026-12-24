import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';
import 'student_form_controls.dart';
import 'student_personal_fields.dart';
import '../core/friendly_error.dart';
import '../core/hierarchy_adapter.dart';

/// Edit an existing student. Returns the changed values to send with PUT,
/// or null if cancelled. Status is not editable here.
Future<Map<String, dynamic>?> showStudentEditForm(
  BuildContext context, {
  required Map<String, dynamic> student,
  required List<dynamic> classes,
  List<dynamic> shifts = const [],
  Future<void> Function(Map<String, dynamic>)? onSubmit,
}) {
  return showEduFlowForm<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _StudentEditForm(
        student: student, classes: classes, shifts: shifts, onSubmit: onSubmit),
  );
}

class _StudentEditForm extends StatefulWidget {
  final Map<String, dynamic> student;
  final List<dynamic> classes;
  final List<dynamic> shifts;
  final Future<void> Function(Map<String, dynamic>)? onSubmit;
  const _StudentEditForm(
      {required this.student,
      required this.classes,
      required this.shifts,
      this.onSubmit});

  @override
  State<_StudentEditForm> createState() => _StudentEditFormState();
}

class _StudentEditFormState extends State<_StudentEditForm> {
  late final TextEditingController _name;
  late final TextEditingController _address;
  int? _shiftId, _initialShift;
  bool get _addressKnown => widget.student.containsKey('address');
  late DateTime? _birthDate, _initialBirthDate;
  String? _gender, _bloodGroup, _initialGender, _initialBloodGroup;
  late final TextEditingController _roll;
  late final TextEditingController _phone;
  late final TextEditingController _parent;
  late final TextEditingController _parentPhone;
  late final TextEditingController _parentEmail;
  int? _classId;
  int? _initialClass;
  bool get _dirty =>
      _birthDate != _initialBirthDate ||
      _gender != _initialGender ||
      _bloodGroup != _initialBloodGroup ||
      _classId != _initialClass ||
      _shiftId != _initialShift ||
      (_addressKnown && _address.text != _s('address')) ||
      _name.text != _s('full_name') ||
      _roll.text != _s('roll_number') ||
      _phone.text != _s('phone') ||
      _parent.text != _s('parent_name') ||
      _parentPhone.text != _s('parent_phone') ||
      _parentEmail.text != _s('parent_email');
  bool _saving = false;
  String? _error;
  String? _nameError(String v) =>
      v.trim().isEmpty ? 'Enter the full name' : null;
  bool get _valid =>
      _nameError(_name.text) == null &&
      studentEmailError(_parentEmail.text) == null;

  String _s(String k) => (widget.student[k] ?? '').toString();

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: _s('full_name'));
    _address = TextEditingController(text: _s('address'));
    _shiftId =
        _initialShift = HierarchyAdapter.asInt(widget.student['shift_id']);
    _birthDate = _initialBirthDate = studentBirthDate(
        widget.student['dob'] ?? widget.student['date_of_birth']);
    _gender = _initialGender =
        _s('gender').trim().isEmpty ? null : _s('gender').toLowerCase();
    _bloodGroup = _initialBloodGroup =
        _s('blood_group').trim().isEmpty ? null : _s('blood_group');
    _roll = TextEditingController(text: _s('roll_number'));
    _phone = TextEditingController(text: _s('phone'));
    _parent = TextEditingController(text: _s('parent_name'));
    _parentPhone = TextEditingController(text: _s('parent_phone'));
    _parentEmail = TextEditingController(text: _s('parent_email'));
    final id = widget.student['class_id'];
    _classId = widget.classes.any((c) => c['id'] == id) ? id as int? : null;
    _initialClass = _classId;
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _address,
      _roll,
      _phone,
      _parent,
      _parentPhone,
      _parentEmail
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _close() {
    if (!_saving) Navigator.of(context).maybePop();
  }

  Future<void> _save() async {
    if (_saving || !_valid) return;
    final values = <String, dynamic>{
      'full_name': _name.text.trim(),
      if (_birthDate != _initialBirthDate && _birthDate != null)
        'dob': studentDateValue(_birthDate!),
      if (_gender != _initialGender && _gender != null) 'gender': _gender,
      if (_bloodGroup != _initialBloodGroup && _bloodGroup != null)
        'blood_group': _bloodGroup,
      if (_classId != null) 'class_id': _classId,
      if (_shiftId != null && _shiftId != _initialShift) 'shift_id': _shiftId,
      if (_addressKnown && _address.text.trim() != _s('address').trim())
        'address': _address.text.trim(),
      'roll_number': _roll.text.trim(),
      'phone': _phone.text.trim(),
      'parent_name': _parent.text.trim(),
      'parent_phone': _parentPhone.text.trim(),
      if (_parentEmail.text.trim().isNotEmpty)
        'parent_email': _parentEmail.text.trim(),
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

  StudentFormField _field(
          TextEditingController ctrl, String label, IconData icon,
          {bool required = false,
          String? glyphName,
          TextInputType? keyboard,
          String? Function(String)? validate,
          TextCapitalization capitalization = TextCapitalization.none}) =>
      StudentFormField(
          controller: ctrl,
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
  Widget build(BuildContext context) {
    return EduFlowDirtyGuard(
        dirty: _dirty,
        saving: _saving,
        child: EduFlowFormSheet(
          title: 'Edit student',
          subtitle: 'Update student academic and contact records',
          icon: Icons.person_rounded,
          error: _error,
          onClose: _close,
          body: Column(mainAxisSize: MainAxisSize.min, children: [
            if (!_valid) ...[
              const StudentValidationNotice(
                  'Correct invalid values to save. Required fields are marked *.'),
              const SizedBox(height: 12),
            ],
            _field(_name, 'Full name', Icons.person_outline_rounded,
                glyphName: 'Student',
                required: true,
                capitalization: TextCapitalization.words,
                validate: _nameError),
            const SizedBox(height: 14),
            EduFlowSearchSelect<int>(
              initialValue: _classId,
              isExpanded: true,
              decoration: const InputDecoration(
                  labelText: 'Class',
                  prefixIcon: EduFlowIcon(Icons.school_outlined, size: 20)),
              items: widget.classes
                  .map((c) => DropdownMenuItem<int>(
                      value: c['id'] as int,
                      child: Text('${c['name']} - ${c['section']}',
                          overflow: TextOverflow.ellipsis)))
                  .toList(),
              onChanged: _saving
                  ? null
                  : (v) => setState(() {
                        _classId = v;
                        final cls = widget.classes
                            .whereType<Map>()
                            .where((c) => HierarchyAdapter.asInt(c['id']) == v)
                            .firstOrNull;
                        final shift = HierarchyAdapter.asInt(cls?['shift_id']);
                        if (shift != null) _shiftId = shift;
                      }),
            ),
            const SizedBox(height: 14),
            if (widget.shifts.isNotEmpty) ...[
              EduFlowSearchSelect<int>(
                value: widget.shifts
                        .any((v) => HierarchyAdapter.asInt(v['id']) == _shiftId)
                    ? _shiftId
                    : null,
                decoration: const InputDecoration(
                    labelText: 'Shift (optional)',
                    prefixIcon: EduFlowIcon(Icons.schedule_outlined)),
                items: [
                  for (final v in widget.shifts.whereType<Map>())
                    if (HierarchyAdapter.asInt(v['id']) != null)
                      DropdownMenuItem(
                          value: HierarchyAdapter.asInt(v['id']),
                          child: Text(v['name']?.toString() ?? 'Shift'))
                ],
                onChanged: _saving ? null : (v) => setState(() => _shiftId = v),
              ),
              const SizedBox(height: 14),
            ],
            _field(_roll, 'Roll number', Icons.badge_outlined),
            const SizedBox(height: 14),
            StudentPersonalFields(
                birthDate: _birthDate,
                gender: _gender,
                bloodGroup: _bloodGroup,
                enabled: !_saving,
                onBirthDate: (v) => setState(() => _birthDate = v),
                onGender: (v) => setState(() => _gender = v),
                onBloodGroup: (v) => setState(() => _bloodGroup = v)),
            const SizedBox(height: 14),
            if (_addressKnown) ...[
              _field(
                  _address, 'Address (optional)', Icons.location_on_outlined),
              const SizedBox(height: 14),
            ],
            _field(_phone, 'Phone', Icons.phone_outlined,
                glyphName: 'StudentPhone', keyboard: TextInputType.phone),
            const SizedBox(height: 14),
            _field(_parent, 'Parent name', Icons.family_restroom_outlined,
                glyphName: 'UserGroup',
                capitalization: TextCapitalization.words),
            const SizedBox(height: 14),
            _field(_parentPhone, 'Parent phone', Icons.phone_outlined,
                glyphName: 'ParentPhone', keyboard: TextInputType.phone),
            const SizedBox(height: 14),
            _field(_parentEmail, 'Parent email (links parent login)',
                Icons.alternate_email_rounded,
                glyphName: 'ParentEmail',
                keyboard: TextInputType.emailAddress,
                validate: studentEmailError),
          ]),
          actions: [
            TextButton(
                onPressed: _saving ? null : _close,
                child: const Text('Cancel')),
            const SizedBox(width: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: _saving || !_valid ? null : _save,
              icon: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : const EduFlowIcon(Icons.save_outlined),
              label: const Text('Save'),
            ),
          ],
        ));
  }
}
