import 'package:flutter/material.dart';
import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';
import 'eduflow_form_sheet.dart';
import 'eduflow_toast.dart';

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
}) async {
  final result = await showEduFlowModal<bool>(
    context: context,
    builder: (ctx) => _StudentRegistrationWizard(
      classes: classes,
      existingStudent: existingStudent,
    ),
  );
  return result == true;
}

class _StudentRegistrationWizard extends StatefulWidget {
  final List<dynamic> classes;
  final Map<String, dynamic>? existingStudent;

  const _StudentRegistrationWizard({
    required this.classes,
    this.existingStudent,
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
  final _phoneCtrl = TextEditingController();
  final _parentCtrl = TextEditingController();
  final _parentPhoneCtrl = TextEditingController();
  final _parentEmailCtrl = TextEditingController();
  final _parentPassCtrl = TextEditingController();
  final _rollCtrl = TextEditingController();
  final _admCtrl = TextEditingController();

  late int _step; // 0 = Add Student, 1 = Enroll Student
  Map<String, dynamic>? _studentRecord;
  int? _classId;
  bool _hidePassword = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.existingStudent != null) {
      _step = 1;
      _studentRecord = Map<String, dynamic>.from(widget.existingStudent!);
      _rollCtrl.text = (_studentRecord?['roll_number'] ?? '').toString();
      _admCtrl.text = (_studentRecord?['admission_number'] ?? '').toString();
      final existingCid = HierarchyAdapter.asInt(_studentRecord?['class_id']);
      if (existingCid != null &&
          widget.classes
              .any((c) => HierarchyAdapter.asInt(c['id']) == existingCid)) {
        _classId = existingCid;
      } else if (widget.classes.isNotEmpty) {
        _classId = HierarchyAdapter.asInt(widget.classes.first['id']);
      }
    } else {
      _step = 0;
      if (widget.classes.isNotEmpty) {
        _classId = HierarchyAdapter.asInt(widget.classes.first['id']);
      }
    }
  }

  @override
  void dispose() {
    for (final c in [
      _nameCtrl,
      _emailCtrl,
      _passCtrl,
      _phoneCtrl,
      _parentCtrl,
      _parentPhoneCtrl,
      _parentEmailCtrl,
      _parentPassCtrl,
      _rollCtrl,
      _admCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submitStep1() async {
    final name = _nameCtrl.text.trim();
    final email = _emailCtrl.text.trim();
    if (name.isEmpty || email.isEmpty) {
      setState(() => _error = 'Please enter student full name and email.');
      return;
    }
    if (_passCtrl.text.length < 8) {
      setState(
          () => _error = 'Use an initial password of at least 8 characters.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final created = await ApiService().post('/students', {
        'full_name': name,
        'email': email,
        'password': _passCtrl.text,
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
      if (!mounted) return;
      final createdMap = created is Map
          ? Map<String, dynamic>.from(created)
          : <String, dynamic>{'full_name': name, 'email': email};
      setState(() {
        _studentRecord = createdMap;
        _admCtrl.text = (createdMap['admission_number'] ?? '').toString();
        _saving = false;
        _step = 1;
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
    Navigator.pop(context, true);
    EduFlowToast.showSuccess(
      context,
      'Student added. You can enroll them into a class anytime.',
    );
  }

  Widget _stepBadge(int index, String label, bool isDark) {
    final active = _step == index;
    final done = _step > index;
    final color = done
        ? const Color(0xFF10B981)
        : (active ? const Color(0xFF6C52FF) : TierPalette.textSecondary(isDark));
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: active || done ? 0.12 : 0.05),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: color.withValues(alpha: active || done ? 0.45 : 0.18),
          ),
        ),
        child: Row(
          children: [
            Icon(
              done
                  ? Icons.check_circle_rounded
                  : (index == 0
                      ? Icons.person_add_alt_1_rounded
                      : Icons.school_rounded),
              size: 16,
              color: color,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: active || done ? FontWeight.w700 : FontWeight.w500,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isStep1 = _step == 0;
    final studentName = (_studentRecord?['full_name'] ?? 'Student').toString();
    final admNo = (_studentRecord?['admission_number'] ?? '').toString();

    return EduFlowFormSheet(
      title: isStep1 ? 'Step 1: Add Student' : 'Step 2: Class Enrollment',
      subtitle: isStep1
          ? 'Register student profile & login first (class enrollment comes next)'
          : 'Assign class, section & roll number for $studentName',
      icon: isStep1 ? Icons.person_add_rounded : Icons.school_rounded,
      error: _error,
      body: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _stepBadge(0, '1. Add Student', isDark),
              const SizedBox(width: 8),
              _stepBadge(1, '2. Enrollment', isDark),
            ],
          ),
          const SizedBox(height: 16),
          if (isStep1) ...[
            TextField(
              controller: _nameCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Student Full Name *',
                hintText: 'e.g. Aarav Sharma',
                prefixIcon: Icon(Icons.person_outline_rounded, size: 20),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _emailCtrl,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                labelText: 'Student Email *',
                hintText: 'student@example.com',
                prefixIcon: Icon(Icons.mail_outline_rounded, size: 20),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _passCtrl,
              obscureText: _hidePassword,
              decoration: InputDecoration(
                labelText: 'Initial Password *',
                helperText: 'At least 8 characters',
                prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
                suffixIcon: IconButton(
                  icon: Icon(
                    _hidePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 20,
                  ),
                  onPressed: () =>
                      setState(() => _hidePassword = !_hidePassword),
                ),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Contact Phone',
                hintText: '+91 98765 43210',
                prefixIcon: Icon(Icons.phone_outlined, size: 20),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _parentCtrl,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Parent / Guardian Name',
                hintText: 'Parent or Guardian Full Name',
                prefixIcon: Icon(Icons.family_restroom_outlined, size: 20),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _parentEmailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Parent Email (for Parent Login)',
                      hintText: 'parent@example.com',
                      prefixIcon: Icon(Icons.alternate_email_rounded, size: 20),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _parentPhoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Parent Phone (SMS/WhatsApp)',
                      hintText: '+91 98765 43210',
                      prefixIcon: Icon(Icons.phone_outlined, size: 20),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _parentPassCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Parent Portal Password (optional)',
                helperText:
                    'Used only if creating a new parent login (existing parent emails link automatically)',
                prefixIcon: Icon(Icons.lock_person_outlined, size: 20),
              ),
            ),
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
                  const Icon(Icons.check_circle_rounded,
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
            if (widget.classes.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.amber.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.amber.withValues(alpha: 0.4)),
                ),
                child: const Text(
                  'No classes created yet. Click "Skip & Enroll Later" to finish adding the student, then enroll them after creating classes.',
                  style: TextStyle(fontSize: 12.5),
                ),
              )
            else ...[
              DropdownButtonFormField<int>(
                value: _classId,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Class & Section *',
                  prefixIcon: Icon(Icons.school_outlined, size: 20),
                ),
                items: widget.classes.map((c) {
                  return DropdownMenuItem<int>(
                    value: HierarchyAdapter.asInt(c['id']),
                    child: Text(
                      '${c['name']} - ${c['section']}',
                      overflow: TextOverflow.ellipsis,
                    ),
                  );
                }).toList(),
                onChanged: (val) => setState(() => _classId = val),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _rollCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Roll Number',
                        hintText: '10A-15',
                        prefixIcon: Icon(Icons.badge_outlined, size: 20),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _admCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Admission No.',
                        hintText: 'ADM-0001',
                        prefixIcon:
                            Icon(Icons.confirmation_number_outlined, size: 20),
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
                onPressed: _saving ? null : () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: _saving ? null : _submitStep1,
                icon: _saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.arrow_forward_rounded, size: 18),
                label: Text(_saving ? 'Saving...' : 'Save Student & Next'),
              ),
            ]
          : [
              TextButton(
                onPressed: _saving
                    ? null
                    : (widget.existingStudent != null
                        ? () => Navigator.pop(context, false)
                        : _skipEnrollment),
                child: Text(widget.existingStudent != null
                    ? 'Cancel'
                    : 'Skip & Enroll Later'),
              ),
              if (widget.classes.isNotEmpty) ...[
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _saving ? null : _submitStep2,
                  icon: _saving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.check_rounded, size: 18),
                  label: Text(_saving ? 'Enrolling...' : 'Complete Enrollment'),
                ),
              ],
            ],
    );
  }
}
