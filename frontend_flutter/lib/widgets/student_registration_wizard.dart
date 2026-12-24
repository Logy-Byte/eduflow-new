import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../core/hierarchy_adapter.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_edit_guard.dart';
import 'eduflow_toast.dart';
import 'student_form_controls.dart';
import 'student_personal_fields.dart';

/// Multi-step non-blocking Student Registration & Class Enrollment modal.
///
/// Step 1: Add Student (creates the student record immediately via POST /students
/// without requiring class/enrollment).
/// Step 2: Enroll Student (assigns Class & Section, Roll Number, Admission No.
/// via POST /students/{id}/enroll, or can be skipped to enroll later).
///
/// Passing [existingStudent] opens directly at Step 2 for an already-registered
/// student. Returns `true` if a student was created or enrolled.
Future<bool> showStudentRegistrationWizard(
  BuildContext context, {
  required List<dynamic> classes,
  Map<String, dynamic>? existingStudent,
  Future<List<dynamic>> Function()? loadClasses,
}) async {
  var created = false;
  final result = await showEduFlowForm<bool>(
    context: context,
    builder: (ctx) => _StudentRegistrationWizard(
      classes: classes,
      loadClasses: loadClasses,
      existingStudent: existingStudent,
      onCreated: () => created = true,
    ),
  );
  return result == true || created;
}

class _StudentRegistrationWizard extends StatefulWidget {
  final List<dynamic> classes;
  final Future<List<dynamic>> Function()? loadClasses;
  final Map<String, dynamic>? existingStudent;
  final VoidCallback onCreated;

  const _StudentRegistrationWizard({
    required this.classes,
    this.loadClasses,
    this.existingStudent,
    required this.onCreated,
  });

  @override
  State<_StudentRegistrationWizard> createState() =>
      _StudentRegistrationWizardState();
}

class _StudentRegistrationWizardState
    extends State<_StudentRegistrationWizard> {
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _phoneCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  DateTime? _birthDate;
  String? _gender, _bloodGroup;
  final _parentCtrl = TextEditingController();
  final _parentPhoneCtrl = TextEditingController();
  final _parentEmailCtrl = TextEditingController();
  final _parentPassCtrl = TextEditingController();
  final _parentConfirmCtrl = TextEditingController();
  final _rollCtrl = TextEditingController();
  final _admCtrl = TextEditingController();

  late int _step; // 0 = Add Student, 1 = Enroll Student
  Map<String, dynamic>? _studentRecord;
  int? _classId;
  late List<dynamic> _classes;
  bool _loadingClasses = false;
  String? _classLoadError;
  bool _hidePassword = true,
      _hideConfirm = true,
      _hideParentPassword = true,
      _hideParentConfirm = true;
  bool _saving = false;
  String? _error;
  int? _initialClass;
  String _initialRoll = '', _initialAdmission = '';
  void _captureEnrollment() {
    _initialClass = _classId;
    _initialRoll = _rollCtrl.text;
    _initialAdmission = _admCtrl.text;
  }

  bool get _dirty => _step == 0
      ? _birthDate != null ||
          _gender != null ||
          _bloodGroup != null ||
          [
            _addressCtrl,
            _nameCtrl,
            _emailCtrl,
            _passCtrl,
            _confirmCtrl,
            _phoneCtrl,
            _parentCtrl,
            _parentPhoneCtrl,
            _parentEmailCtrl,
            _parentPassCtrl,
            _parentConfirmCtrl
          ].any((c) => c.text.isNotEmpty)
      : _classId != _initialClass ||
          _rollCtrl.text != _initialRoll ||
          _admCtrl.text != _initialAdmission;

  @override
  void initState() {
    super.initState();
    _classes = widget.classes;
    if (widget.existingStudent != null) {
      _step = 1;
      _studentRecord = Map<String, dynamic>.from(widget.existingStudent!);
      _rollCtrl.text = (_studentRecord?['roll_number'] ?? '').toString();
      _admCtrl.text = (_studentRecord?['admission_number'] ?? '').toString();
      final existingCid = HierarchyAdapter.asInt(_studentRecord?['class_id']);
      if (existingCid != null &&
          _classes.any((c) => HierarchyAdapter.asInt(c['id']) == existingCid)) {
        _classId = existingCid;
      } else if (_classes.isNotEmpty) {
        _classId = HierarchyAdapter.asInt(_classes.first['id']);
      }
    } else {
      _step = 0;
      if (_classes.isNotEmpty) {
        _classId = HierarchyAdapter.asInt(_classes.first['id']);
      }
    }
    _captureEnrollment();
    if (widget.loadClasses != null) _refreshClasses();
  }

  Future<void> _refreshClasses() async {
    final load = widget.loadClasses;
    if (load == null || _loadingClasses) return;
    setState(() {
      _loadingClasses = true;
      _classLoadError = null;
    });
    try {
      final next = await load();
      if (!mounted) return;
      setState(() {
        _classes = next;
        if (!_classes.any((c) => HierarchyAdapter.asInt(c['id']) == _classId)) {
          _classId = _classes.isEmpty
              ? null
              : HierarchyAdapter.asInt(_classes.first['id']);
        }
        if (_step == 0) _captureEnrollment();
        _loadingClasses = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingClasses = false;
        _classLoadError = friendlyError(e);
      });
    }
  }

  @override
  void dispose() {
    for (final c in [
      _nameCtrl,
      _emailCtrl,
      _passCtrl,
      _confirmCtrl,
      _phoneCtrl,
      _addressCtrl,
      _parentCtrl,
      _parentPhoneCtrl,
      _parentEmailCtrl,
      _parentPassCtrl,
      _parentConfirmCtrl,
      _rollCtrl,
      _admCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _nameError(String v) =>
      v.trim().isEmpty ? 'Enter the full name' : null;
  String? _passError(String v) => v.length < 8
      ? 'Use at least 8 characters'
      : v.length > 128
          ? 'Use at most 128 characters'
          : null;
  String? _confirmError(String v) =>
      v != _passCtrl.text || v.isEmpty ? 'Passwords must match' : null;
  String? _parentPassError(String v) {
    if (v.trim().isEmpty) return null;
    if (_parentEmailCtrl.text.trim().isEmpty)
      return 'Enter the parent email to set their password';
    if (v.trim().length < 6) return 'Use at least 6 characters or leave blank';
    if (v.trim().length > 128) return 'Use at most 128 characters';
    return null;
  }

  String? _parentConfirmError(String v) =>
      _parentPassCtrl.text.trim().isNotEmpty &&
              v.trim() != _parentPassCtrl.text.trim()
          ? 'Parent passwords must match'
          : null;
  List<String> get _problems => [
        _nameError(_nameCtrl.text),
        studentEmailError(_emailCtrl.text, required: true),
        _passError(_passCtrl.text),
        _confirmError(_confirmCtrl.text),
        studentEmailError(_parentEmailCtrl.text),
        _parentPassError(_parentPassCtrl.text),
        _parentConfirmError(_parentConfirmCtrl.text),
      ].whereType<String>().toList();

  void _fieldChanged() => setState(() {});
  void _close() {
    if (!_saving)
      Navigator.of(context)
          .maybePop(_step == 1 && widget.existingStudent == null);
  }

  Future<void> _submitStep1() async {
    if (_saving || _problems.isNotEmpty) return;
    final name = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim();

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final created = await ApiService().post('/students', {
        'full_name': name,
        'email': email,
        'password': _passCtrl.text,
        if (_birthDate != null) 'dob': studentDateValue(_birthDate!),
        if (_gender != null) 'gender': _gender,
        if (_bloodGroup != null) 'blood_group': _bloodGroup,
        if (_addressCtrl.text.trim().isNotEmpty)
          'address': _addressCtrl.text.trim(),
        if (_phoneCtrl.text.trim().isNotEmpty) 'phone': _phoneCtrl.text.trim(),
        if (_parentCtrl.text.trim().isNotEmpty)
          'parent_name': _parentCtrl.text.trim(),
        if (_parentPhoneCtrl.text.trim().isNotEmpty)
          'parent_phone': _parentPhoneCtrl.text.trim(),
        if (_parentEmailCtrl.text.trim().isNotEmpty)
          'parent_email': _parentEmailCtrl.text.trim(),
        if (_parentPassCtrl.text.trim().length >= 6)
          'parent_password': _parentPassCtrl.text.trim(),
      });
      widget.onCreated();
      if (!mounted) return;
      final createdMap = created is Map
          ? Map<String, dynamic>.from(created)
          : <String, dynamic>{'full_name': name, 'email': email};
      setState(() {
        _studentRecord = createdMap;
        _admCtrl.text = (createdMap['admission_number'] ?? '').toString();
        _saving = false;
        _step = 1;
        _captureEnrollment();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = friendlyError(e);
      });
    }
  }

  Future<void> _submitStep2() async {
    if (_saving) return;
    final studentId = HierarchyAdapter.asInt(_studentRecord?['id']);
    if (studentId == null) {
      setState(() => _error = 'Student record ID missing.');
      return;
    }
    if (_classId == null) {
      setState(() => _error = 'Select a class & section or skip enrollment.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await ApiService().post('/students/$studentId/enroll', {
        'class_id': _classId,
        if (_rollCtrl.text.trim().isNotEmpty)
          'roll_number': _rollCtrl.text.trim(),
        if (_admCtrl.text.trim().isNotEmpty)
          'admission_number': _admCtrl.text.trim(),
      });
      if (!mounted) return;
      Navigator.pop(context, true);
      EduFlowToast.showSuccess(
        context,
        'Student enrolled in class successfully.',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = friendlyError(e);
      });
    }
  }

  void _skipEnrollment() {
    Navigator.of(context).maybePop(true);
  }

  Widget _stepBadge(int index, String label) {
    final cs = Theme.of(context).colorScheme;
    final active = _step == index, done = _step > index;
    final color = active || done ? cs.primary : cs.onSurfaceVariant;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 180);
    return Expanded(
        child: Semantics(
      label:
          'Step ${index + 1}: $label, ${done ? 'complete' : active ? 'current' : 'upcoming'}',
      excludeSemantics: true,
      child: Column(children: [
        AnimatedContainer(
            duration: duration,
            width: 36,
            height: 36,
            decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: active || done
                    ? cs.primaryContainer
                    : cs.surfaceContainerHigh,
                border: Border.all(color: color)),
            child: EduFlowIcon(
                done
                    ? Icons.check_rounded
                    : index == 0
                        ? Icons.person_add_alt_1_rounded
                        : Icons.school_rounded,
                color: color,
                size: 19)),
        const SizedBox(height: 6),
        Text(label,
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 12,
                color: color,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500)),
      ]),
    ));
  }

  StudentFormField _field(
          TextEditingController ctrl, String label, IconData icon,
          {bool required = false,
          String? glyphName,
          TextInputType? keyboard,
          String? hint,
          String? helper,
          String? Function(String)? validate,
          bool obscure = false,
          Widget? suffix,
          TextCapitalization capitalization = TextCapitalization.none}) =>
      StudentFormField(
          controller: ctrl,
          label: label,
          icon: icon,
          glyphName: glyphName,
          required: required,
          enabled: !_saving,
          keyboardType: keyboard,
          hint: hint,
          helperText: helper,
          validate: validate,
          obscure: obscure,
          suffix: suffix,
          capitalization: capitalization,
          onChanged: _fieldChanged);

  @override
  Widget build(BuildContext context) {
    final isStep1 = _step == 0;
    final studentName = (_studentRecord?['full_name'] ?? 'Student').toString();
    final admNo = (_studentRecord?['admission_number'] ?? '').toString();

    return EduFlowDirtyGuard(
        dirty: _dirty,
        saving: _saving,
        child: EduFlowFormSheet(
          title: isStep1 ? 'Step 1: Add Student' : 'Step 2: Class Enrollment',
          icon: isStep1 ? Icons.person_add_rounded : Icons.school_rounded,
          error: _error,
          onClose: _close,
          body: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LayoutBuilder(builder: (context, bounds) {
                final cs = Theme.of(context).colorScheme;
                final reduced = MediaQuery.disableAnimationsOf(context) ||
                    MediaQuery.accessibleNavigationOf(context);
                return Stack(children: [
                  Positioned(
                      top: 17,
                      left: bounds.maxWidth / 4,
                      right: bounds.maxWidth / 4,
                      child: AnimatedContainer(
                          key: const ValueKey('student-step-connector'),
                          duration: reduced
                              ? Duration.zero
                              : const Duration(milliseconds: 180),
                          height: 2,
                          decoration: BoxDecoration(
                              color: _step > 0 ? cs.primary : cs.outlineVariant,
                              borderRadius: BorderRadius.circular(2)))),
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _stepBadge(0, 'Add student'),
                    _stepBadge(1, 'Enrollment')
                  ]),
                ]);
              }),
              const SizedBox(height: 16),
              if (isStep1) ...[
                _field(_nameCtrl, 'Student Full Name',
                    Icons.person_outline_rounded,
                    glyphName: 'Student',
                    required: true,
                    hint: 'e.g. Aarav Sharma',
                    capitalization: TextCapitalization.words,
                    validate: _nameError),
                const SizedBox(height: 14),
                _field(_emailCtrl, 'Student Email', Icons.mail_outline_rounded,
                    glyphName: 'StudentEmail',
                    required: true,
                    keyboard: TextInputType.emailAddress,
                    hint: 'student@example.com',
                    helper: 'Required for student login. Format check only.',
                    validate: (v) => studentEmailError(v, required: true)),
                const SizedBox(height: 14),
                _field(
                    _passCtrl, 'Initial Password', Icons.lock_outline_rounded,
                    glyphName: 'StudentLock',
                    required: true,
                    helper: '8–128 characters',
                    validate: _passError,
                    obscure: _hidePassword,
                    suffix: StudentPasswordEye(
                        hidden: _hidePassword,
                        enabled: !_saving,
                        toggle: () =>
                            setState(() => _hidePassword = !_hidePassword))),
                const SizedBox(height: 14),
                _field(_confirmCtrl, 'Confirm Initial Password',
                    Icons.lock_reset_rounded,
                    required: true,
                    validate: _confirmError,
                    obscure: _hideConfirm,
                    suffix: StudentPasswordEye(
                        hidden: _hideConfirm,
                        enabled: !_saving,
                        toggle: () =>
                            setState(() => _hideConfirm = !_hideConfirm))),
                const SizedBox(height: 14),
                StudentPersonalFields(
                    birthDate: _birthDate,
                    gender: _gender,
                    bloodGroup: _bloodGroup,
                    enabled: !_saving,
                    allowClearDate: true,
                    onBirthDate: (v) => setState(() => _birthDate = v),
                    onGender: (v) => setState(() => _gender = v),
                    onBloodGroup: (v) => setState(() => _bloodGroup = v)),
                const SizedBox(height: 14),
                _field(_addressCtrl, 'Address (optional)',
                    Icons.location_on_outlined),
                const SizedBox(height: 14),
                _field(_phoneCtrl, 'Contact Phone', Icons.phone_outlined,
                    glyphName: 'StudentPhone',
                    keyboard: TextInputType.phone,
                    hint: '+91 98765 43210'),
                const SizedBox(height: 14),
                _field(_parentCtrl, 'Parent / Guardian Name',
                    Icons.family_restroom_outlined,
                    glyphName: 'UserGroup',
                    capitalization: TextCapitalization.words),
                const SizedBox(height: 14),
                _field(_parentEmailCtrl, 'Parent Email (for Parent Login)',
                    Icons.alternate_email_rounded,
                    glyphName: 'ParentEmail',
                    keyboard: TextInputType.emailAddress,
                    hint: 'parent@example.com',
                    validate: studentEmailError),
                const SizedBox(height: 14),
                _field(_parentPhoneCtrl, 'Parent Phone (SMS/WhatsApp)',
                    Icons.phone_outlined,
                    glyphName: 'ParentPhone',
                    keyboard: TextInputType.phone,
                    hint: '+91 98765 43210'),
                const SizedBox(height: 14),
                _field(_parentPassCtrl, 'Parent Portal Password (optional)',
                    Icons.lock_person_outlined,
                    glyphName: 'ParentLock',
                    helper:
                        'For a new parent login only; existing parent emails link automatically.',
                    validate: _parentPassError,
                    obscure: _hideParentPassword,
                    suffix: StudentPasswordEye(
                        hidden: _hideParentPassword,
                        enabled: !_saving,
                        toggle: () => setState(
                            () => _hideParentPassword = !_hideParentPassword))),
                if (_parentPassCtrl.text.trim().isNotEmpty) ...[
                  const SizedBox(height: 14),
                  _field(_parentConfirmCtrl, 'Confirm Parent Password',
                      Icons.lock_reset_rounded,
                      glyphName: 'ParentLock',
                      required: true,
                      validate: _parentConfirmError,
                      obscure: _hideParentConfirm,
                      suffix: StudentPasswordEye(
                          hidden: _hideParentConfirm,
                          enabled: !_saving,
                          toggle: () => setState(
                              () => _hideParentConfirm = !_hideParentConfirm))),
                ],
              ] else ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: const Color(0xFF10B981).withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    children: [
                      const EduFlowIcon(Icons.check_circle_rounded,
                          color: Color(0xFF10B981), size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          admNo.isNotEmpty
                              ? '$studentName saved ($admNo). Complete enrollment now or skip for later.'
                              : '$studentName saved. Complete enrollment now or skip for later.',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (_loadingClasses) ...[
                  const LinearProgressIndicator(minHeight: 2),
                  const SizedBox(height: 10),
                ],
                if (_classLoadError != null) ...[
                  Text('Class list unavailable: $_classLoadError'),
                  TextButton(
                      onPressed: _refreshClasses,
                      child: const Text('Retry classes')),
                ],
                if (_classes.isEmpty &&
                    !_loadingClasses &&
                    _classLoadError == null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: Colors.amber.withValues(alpha: 0.4)),
                    ),
                    child: const Text(
                      'No classes created yet. Click "Skip & Enroll Later" to finish adding the student, then enroll them after creating classes.',
                      style: TextStyle(fontSize: 12.5),
                    ),
                  )
                else if (_classes.isNotEmpty) ...[
                  EduFlowSearchSelect<int>(
                    searchTitle: 'Class & Section',
                    value: _classId,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      label:
                          StudentFormLabel('Class & Section', required: true),
                      prefixIcon: EduFlowIcon(Icons.school_outlined, size: 20),
                    ),
                    items: _classes.map((c) {
                      return DropdownMenuItem<int>(
                        value: HierarchyAdapter.asInt(c['id']),
                        child: Text(
                          '${c['name']} - ${c['section']}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    }).toList(),
                    onChanged: _saving
                        ? null
                        : (val) => setState(() => _classId = val),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _rollCtrl,
                          onChanged: (_) => _fieldChanged(),
                          enabled: !_saving,
                          decoration: const InputDecoration(
                            labelText: 'Roll Number',
                            hintText: '10A-15',
                            prefixIcon:
                                EduFlowIcon(Icons.badge_outlined, size: 20),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _admCtrl,
                          onChanged: (_) => _fieldChanged(),
                          enabled: !_saving,
                          decoration: const InputDecoration(
                            labelText: 'Admission No.',
                            hintText: 'ADM-0001',
                            prefixIcon: EduFlowIcon(
                                Icons.confirmation_number_outlined,
                                size: 20),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ],
          ),
          actions: isStep1
              ? [
                  TextButton(
                    onPressed: _saving ? null : _close,
                    child: const Text('Cancel'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    style:
                        FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                    onPressed:
                        _saving || _problems.isNotEmpty ? null : _submitStep1,
                    icon: _saving
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const EduFlowIcon(Icons.arrow_forward_rounded,
                            size: 18),
                    label: Text(_saving ? 'Saving...' : 'Save Student & Next'),
                  ),
                ]
              : [
                  TextButton(
                    onPressed: _saving
                        ? null
                        : (widget.existingStudent != null
                            ? _close
                            : _skipEnrollment),
                    child: Text(widget.existingStudent != null
                        ? 'Cancel'
                        : 'Skip & Enroll Later'),
                  ),
                  if (_classes.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48)),
                      onPressed: _saving ||
                              _classId == null ||
                              HierarchyAdapter.asInt(_studentRecord?['id']) ==
                                  null
                          ? null
                          : _submitStep2,
                      icon: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : const EduFlowIcon(Icons.check_rounded, size: 18),
                      label: Text(
                          _saving ? 'Enrolling...' : 'Complete Enrollment'),
                    ),
                  ],
                ],
        ));
  }
}
