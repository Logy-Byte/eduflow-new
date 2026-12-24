import 'package:flutter/material.dart';
import '../core/friendly_error.dart';
import '../core/api_service.dart';
import 'eduflow_icon.dart';
import 'eduflow_search_select.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';
import 'student_form_controls.dart';

const facultyEmploymentTypes = <String, String>{
  'permanent': 'Permanent',
  'visiting_lecturer': 'Visiting lecturer',
  'adjunct': 'Adjunct',
  'tutor': 'Tutor',
};

String? facultyHoursError(String value) {
  if (value.trim().isEmpty) return null;
  final n = double.tryParse(value.trim());
  // Actual current Create/List endpoints default a supplied zero to 24.
  // Omit blank for the institution default; restrict explicit values until
  // the paired backend correction is deployed.
  return n == null || !n.isFinite || n <= 0 || n > 168
      ? 'Enter hours greater than 0 and at most 168'
      : null;
}

String? facultyRateError(String value) {
  if (value.trim().isEmpty) return null;
  final n = double.tryParse(value.trim());
  return n == null || !n.isFinite || n < 0
      ? 'Enter a non-negative amount'
      : null;
}

int? facultyReferenceId(Object? value) =>
    value is int ? value : int.tryParse('$value');

class FacultyReferenceChoices {
  const FacultyReferenceChoices(
      {this.departments = const {}, this.shifts = const {}});
  final Map<int, String> departments, shifts;
  static Map<int, String> _items(
      Iterable<dynamic> rows, String idKey, String labelKey) {
    final values = <int, String>{};
    for (final row in rows.whereType<Map>()) {
      final id = facultyReferenceId(row[idKey]);
      final name = (row[labelKey] ?? '').toString().trim();
      if (id != null && id > 0 && name.isNotEmpty) values[id] = name;
    }
    return values;
  }

  static FacultyReferenceChoices fromTeachers(Iterable<dynamic> teachers) =>
      FacultyReferenceChoices(
          departments: _items(teachers, 'department_id', 'department_name'),
          shifts: _items(teachers, 'shift_id', 'shift_name'));
  // A failed/unauthorized lookup must never invent an ID. Already authorized
  // teacher names/IDs are a safe fallback, including an existing assignment.
  static Future<FacultyReferenceChoices> load(
      Iterable<dynamic> teachers) async {
    final known = fromTeachers(teachers);
    Future<List<dynamic>> get(String path) async {
      try {
        final response = await ApiService().get(path);
        return response is List ? response : [];
      } catch (_) {
        return [];
      }
    }

    final lists = await Future.wait([get('/departments'), get('/shifts')]);
    return FacultyReferenceChoices(
        departments: {...known.departments, ..._items(lists[0], 'id', 'name')},
        shifts: {...known.shifts, ..._items(lists[1], 'id', 'name')});
  }
}

/// Shared typed, searchable professional reference controls. An existing
/// assignment cannot be cleared because the current TeacherUpdate treats null
/// as "unchanged". No raw IDs or fabricated options are offered.
class FacultyReferenceFields extends StatelessWidget {
  const FacultyReferenceFields(
      {super.key,
      this.references,
      this.fallback = const FacultyReferenceChoices(),
      required this.department,
      required this.shift,
      required this.employmentType,
      this.editing = false,
      this.allowEmptyDepartment = true,
      this.allowEmptyShift = true,
      this.allowEmptyEmployment = true,
      required this.enabled,
      required this.onDepartment,
      required this.onShift,
      required this.onEmployment});
  final Future<FacultyReferenceChoices>? references;
  final FacultyReferenceChoices fallback;
  final int? department, shift;
  final String? employmentType;
  final bool editing,
      allowEmptyDepartment,
      allowEmptyShift,
      allowEmptyEmployment,
      enabled;
  final ValueChanged<int?> onDepartment, onShift;
  final ValueChanged<String?> onEmployment;
  @override
  Widget build(BuildContext context) => FutureBuilder<FacultyReferenceChoices>(
      future: references,
      builder: (context, snapshot) {
        final choices = snapshot.data ?? fallback;
        Widget select(
            String label,
            IconData icon,
            int? value,
            Map<int, String> items,
            bool allowEmpty,
            ValueChanged<int?> changed) {
          final valid = {...items};
          if (value != null && !valid.containsKey(value))
            valid[value] = 'Current assignment';
          final entries = valid.entries.toList()
            ..sort((a, b) => a.value.compareTo(b.value));
          return EduFlowSearchSelect<int>(
              value: value,
              searchTitle: label,
              decoration: InputDecoration(
                  labelText: label,
                  prefixIcon: EduFlowIcon(icon, size: 20),
                  helperText: items.isEmpty
                      ? (snapshot.connectionState == ConnectionState.waiting
                          ? 'Loading available choices…'
                          : 'No available choices.')
                      : null),
              hint: const Text('Not assigned'),
              items: [
                if (allowEmpty)
                  const DropdownMenuItem<int>(
                      value: null, child: Text('Not assigned')),
                for (final e in entries)
                  DropdownMenuItem<int>(value: e.key, child: Text(e.value))
              ],
              onChanged: enabled && items.isNotEmpty ? changed : null);
        }

        final employment = {...facultyEmploymentTypes};
        if (employmentType != null && !employment.containsKey(employmentType))
          employment[employmentType!] = employmentType!.replaceAll('_', ' ');
        return Column(mainAxisSize: MainAxisSize.min, children: [
          select('Department', Icons.apartment_outlined, department,
              choices.departments, allowEmptyDepartment, onDepartment),
          const SizedBox(height: 14),
          select('Shift', Icons.schedule_outlined, shift, choices.shifts,
              allowEmptyShift, onShift),
          const SizedBox(height: 14),
          EduFlowSearchSelect<String>(
              value: employmentType,
              searchTitle: 'Employment type',
              decoration: const InputDecoration(
                  labelText: 'Employment type',
                  prefixIcon:
                      EduFlowIcon(Icons.work_history_outlined, size: 20)),
              hint: Text(editing ? 'Not set' : 'Use institution default'),
              items: [
                if (allowEmptyEmployment)
                  DropdownMenuItem<String>(
                      value: null,
                      child: Text(
                          editing ? 'Not set' : 'Use institution default')),
                for (final e in employment.entries)
                  DropdownMenuItem(value: e.key, child: Text(e.value))
              ],
              onChanged: enabled ? onEmployment : null),
        ]);
      });
}

/// No default password. Optional callback performs the existing authorized API
/// mutation while the sheet stays open; null retains return-values-only mode.
Future<Map<String, dynamic>?> showFacultyForm(BuildContext context,
    {Future<void> Function(Map<String, dynamic>)? onSubmit,
    Future<FacultyReferenceChoices>? references,
    FacultyReferenceChoices fallback = const FacultyReferenceChoices()}) {
  return showEduFlowForm<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => _FacultyForm(
        onSubmit: onSubmit, references: references, fallback: fallback),
  );
}

class _FacultyForm extends StatefulWidget {
  final Future<void> Function(Map<String, dynamic>)? onSubmit;
  final Future<FacultyReferenceChoices>? references;
  final FacultyReferenceChoices fallback;
  const _FacultyForm({this.onSubmit, this.references, required this.fallback});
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
  final _specialization = TextEditingController();
  final _hours = TextEditingController(), _rate = TextEditingController();
  int? _department, _shift;
  String? _employment;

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
      _confirmError(_confirm.text) == null &&
      facultyHoursError(_hours.text) == null &&
      facultyRateError(_rate.text) == null;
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
      _designation,
      _specialization,
      _hours,
      _rate
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _dirty =>
      [
        _name,
        _email,
        _password,
        _confirm,
        _phone,
        _code,
        _qualification,
        _designation,
        _specialization,
        _hours,
        _rate
      ].any((c) => c.text.isNotEmpty) ||
      _department != null ||
      _shift != null ||
      _employment != null;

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
      if (opt(_specialization) != null) 'specialization': opt(_specialization),
      if (_department != null) 'department_id': _department,
      if (_shift != null) 'shift_id': _shift,
      if (_employment != null) 'employment_type': _employment,
      if (opt(_hours) != null) 'max_weekly_hours': double.parse(opt(_hours)!),
      if (opt(_rate) != null) 'hourly_rate': double.parse(opt(_rate)!),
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
              onDepartment: (v) => setState(() => _department = v),
              onShift: (v) => setState(() => _shift = v),
              onEmployment: (v) => setState(() => _employment = v)),
          const SizedBox(height: 14),
          _field(_hours, 'Maximum weekly hours', Icons.access_time_outlined,
              keyboard: const TextInputType.numberWithOptions(decimal: true),
              validate: facultyHoursError,
              helper:
                  'Blank uses the server default (24 hours). The current API converts zero to 24, so enter a positive value.'),
          const SizedBox(height: 14),
          _field(_rate, 'Hourly rate', Icons.payments_outlined,
              keyboard: const TextInputType.numberWithOptions(decimal: true),
              validate: facultyRateError,
              helper: 'Optional amount in institution currency.'),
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
                      EduFlowIcon(Icons.person_add_outlined, size: 18),
                      SizedBox(width: 8),
                      Text('Add')
                    ])),
        ],
      ));
}
