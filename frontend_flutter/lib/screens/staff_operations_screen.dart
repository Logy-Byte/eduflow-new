import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';
import '../state/auth_provider.dart';
import '../state/hierarchy_provider.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';

class StaffOperationsScreen extends StatefulWidget {
  const StaffOperationsScreen({super.key});

  @override
  State<StaffOperationsScreen> createState() => _StaffOperationsScreenState();
}

class _StaffOperationsScreenState extends State<StaffOperationsScreen> {
  int _selectedModule = 0;
  bool _isLoading = true;

  List<dynamic> _teachers = [];
  List<dynamic> _shifts = [];
  List<dynamic> _subjects = [];
  List<dynamic> _classes = [];
  List<dynamic> _timetableSlots = [];
  List<dynamic> _workload = [];
  List<dynamic> _exams = [];

  // Fallback local storage when mounted without HierarchyProvider in isolated tests
  final List<Map<String, dynamic>> _localPunches = [];
  final List<Map<String, dynamic>> _localLeaves = [];
  final List<Map<String, dynamic>> _localSubs = [];
  final Map<String, double> _localSyllabus = {};
  final List<Map<String, dynamic>> _localDuties = [];
  final List<Map<String, dynamic>> _localClaims = [];

  // Substitution Engine controls
  int? _absentTeacherUserId;
  int _subDay = 0;
  int? _selectedSlotId;

  static const List<String> _modules = [
    'Attendance & Leave',
    'Payroll & Salary',
    'Lesson Plans',
    'Substitution Engine',
    'Duties & Appraisals',
  ];

  static const List<String> _dayNames = [
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat'
  ];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<List<dynamic>> _safeGetList(String path) async {
    try {
      final res = await ApiService().get(path);
      return res is List ? res : const [];
    } catch (_) {
      return const [];
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    await HierarchyProvider.maybeOf(context, listen: false)?.ensureLocalLoaded();
    final results = await Future.wait<List<dynamic>>([
      _safeGetList('/teachers'),
      _safeGetList('/shifts'),
      _safeGetList('/subjects'),
      _safeGetList('/classes'),
      _safeGetList('/timetable'),
      _safeGetList('/timetable/workload'),
      _safeGetList('/exams'),
    ]);
    if (!mounted) return;
    setState(() {
      _teachers = results[0];
      _shifts = results[1];
      _subjects = results[2];
      _classes = results[3];
      _timetableSlots = results[4];
      _workload = results[5];
      _exams = results[6];
      if (_teachers.isNotEmpty && _absentTeacherUserId == null) {
        _absentTeacherUserId = HierarchyAdapter.asInt(
            _teachers.first['user_id'] ?? _teachers.first['id']);
      }
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final hierarchy = HierarchyProvider.maybeOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final facultyProfiles = HierarchyAdapter.buildCrossWingFaculty(
      teachers: _teachers,
      classes: _classes,
      subjects: _subjects,
      timetableSlots: _timetableSlots,
      workload: _workload,
      institutionType: auth.org?.institutionType,
    );

    return Scaffold(
      backgroundColor:
          isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      appBar: AppBar(
        title: const Text('Staff & Faculty Operations',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: 'Refresh operations',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: _loadData,
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_isLoading) const LinearProgressIndicator(minHeight: 2),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
            child: EduFlowFilterTabs<int>(
              items: List.generate(_modules.length, (i) => i),
              selectedItem: _selectedModule,
              labelBuilder: (i) => _modules[i],
              onSelected: (i) => setState(() => _selectedModule = i),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              child: _buildActiveModule(
                auth: auth,
                hierarchy: hierarchy,
                facultyProfiles: facultyProfiles,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActiveModule({
    required AuthProvider auth,
    required HierarchyProvider? hierarchy,
    required List<FacultyCrossWingProfile> facultyProfiles,
  }) {
    switch (_selectedModule) {
      case 0:
        return _buildAttendanceLeaveModule(auth, hierarchy);
      case 1:
        return _buildPayrollModule(auth, hierarchy, facultyProfiles);
      case 2:
        return _buildLessonPlansModule(hierarchy);
      case 3:
        return _buildSubstitutionModule(hierarchy, facultyProfiles);
      case 4:
      default:
        return _buildDutiesAppraisalsModule(hierarchy, facultyProfiles);
    }
  }

  // ---- Module 1: Staff Attendance & Leave ----
  Widget _buildAttendanceLeaveModule(
    AuthProvider auth,
    HierarchyProvider? hierarchy,
  ) {
    final punches = hierarchy?.attendancePunches ?? _localPunches;
    final leaves = hierarchy?.leaveRequests ?? _localLeaves;
    final staffName = auth.user?.fullName ?? 'Faculty Member';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        EduFlowCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: TierPalette.staffIndigo.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.fingerprint_rounded,
                        color: TierPalette.staffIndigo, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Live Staff Check-In / Check-Out',
                          style: TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        Text(
                          'Active Shift: ${_shifts.isNotEmpty ? _shifts.first['name'] : 'Morning Regular'}',
                          style: TextStyle(
                              fontSize: 12, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: () async {
                      if (hierarchy != null) {
                        await hierarchy.recordStaffPunch(
                          staffName: staffName,
                          type: 'CHECK-IN',
                          shiftName: _shifts.isNotEmpty
                              ? '${_shifts.first['name']}'
                              : null,
                        );
                      } else {
                        setState(() {
                          _localPunches.insert(0, {
                            'staff_name': staffName,
                            'type': 'CHECK-IN',
                            'shift_name': 'Regular Shift',
                            'timestamp': DateTime.now().toIso8601String(),
                          });
                        });
                      }
                      if (mounted) {
                        EduFlowToast.showSuccess(
                            context, 'Checked in at ${_hhmmNow()}.');
                      }
                    },
                    icon: const Icon(Icons.login_rounded, size: 17),
                    label: const Text('Check In Now'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      if (hierarchy != null) {
                        await hierarchy.recordStaffPunch(
                          staffName: staffName,
                          type: 'CHECK-OUT',
                        );
                      } else {
                        setState(() {
                          _localPunches.insert(0, {
                            'staff_name': staffName,
                            'type': 'CHECK-OUT',
                            'shift_name': 'Regular Shift',
                            'timestamp': DateTime.now().toIso8601String(),
                          });
                        });
                      }
                      if (mounted) {
                        EduFlowToast.showSuccess(
                            context, 'Checked out at ${_hhmmNow()}.');
                      }
                    },
                    icon: const Icon(Icons.logout_rounded, size: 17),
                    label: const Text('Check Out'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _openLeaveRequestSheet(auth, hierarchy),
                    icon: const Icon(Icons.event_note_rounded, size: 17),
                    label: const Text('Apply Leave'),
                  ),
                ],
              ),
              if (punches.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Divider(height: 1),
                const SizedBox(height: 10),
                ...punches.take(4).map((p) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('${p['staff_name']} · ${p['type']}',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w600, fontSize: 12.5)),
                          Text(
                            '${p['timestamp']}'.split('T').last.substring(0, 5),
                            style: TierPalette.tabular(
                              TextStyle(
                                  fontSize: 12, color: Colors.grey.shade600),
                            ),
                          ),
                        ],
                      ),
                    )),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        const Text('Shifts & Duty Roster',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        const SizedBox(height: 8),
        if (_shifts.isEmpty)
          const EduFlowCard(
            child: Text('No shifts configured yet. Configure shifts in Settings.'),
          )
        else
          ..._shifts.map((sh) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: EduFlowCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const Icon(Icons.schedule_rounded,
                          color: AppConstants.primaryIndigo),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${sh['name']}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 14)),
                            Text(
                              '${sh['start_time']} – ${sh['end_time']} · ${(sh['shift_type'] ?? 'regular').toString().toUpperCase()}',
                              style: TextStyle(
                                  fontSize: 12, color: Colors.grey.shade600),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              )),
        const SizedBox(height: 14),
        const Text('Leave Request & Approval Queue',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
        const SizedBox(height: 8),
        if (leaves.isEmpty)
          const EduFlowCard(
            child: Text('No pending leave applications.'),
          )
        else
          ...leaves.map((lv) {
            final status = (lv['status'] ?? 'pending').toString();
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: EduFlowCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '${lv['faculty_name']} · ${lv['leave_type']}',
                            style: const TextStyle(
                                fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                        ),
                        status == 'approved'
                            ? EduFlowStatusBadge.active(
                                label: 'APPROVED', showArrow: false)
                            : EduFlowStatusBadge.pending(
                                label: status.toUpperCase(), showArrow: false),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text('${lv['date_range']} — ${lv['reason']}',
                        style: TextStyle(
                            fontSize: 12, color: Colors.grey.shade600)),
                    if (status == 'pending' &&
                        auth.hasPermission('teachers.manage')) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          TextButton(
                            onPressed: () async {
                              if (hierarchy != null) {
                                await hierarchy.updateLeaveStatus(
                                    lv['id'] as int, 'approved');
                              } else {
                                setState(() => lv['status'] = 'approved');
                              }
                            },
                            child: const Text('Approve'),
                          ),
                          TextButton(
                            onPressed: () async {
                              if (hierarchy != null) {
                                await hierarchy.updateLeaveStatus(
                                    lv['id'] as int, 'rejected');
                              } else {
                                setState(() => lv['status'] = 'rejected');
                              }
                            },
                            child: const Text('Reject'),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Future<void> _openLeaveRequestSheet(
      AuthProvider auth, HierarchyProvider? hierarchy) async {
    final rangeCtrl = TextEditingController(text: '2026-12-20 to 2026-12-21');
    final reasonCtrl = TextEditingController();
    String leaveType = 'Casual Leave';
    await showEduFlowModal<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => EduFlowFormSheet(
          title: 'Submit Leave Application',
          icon: Icons.event_available_rounded,
          body: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: leaveType,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Leave Category'),
                items: const [
                  DropdownMenuItem(
                      value: 'Casual Leave', child: Text('Casual Leave')),
                  DropdownMenuItem(
                      value: 'Medical Leave', child: Text('Medical Leave')),
                  DropdownMenuItem(
                      value: 'Academic Duty', child: Text('Academic Duty')),
                ],
                onChanged: (v) =>
                    setModal(() => leaveType = v ?? 'Casual Leave'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: rangeCtrl,
                decoration: const InputDecoration(labelText: 'Date Range'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Reason'),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final name = auth.user?.fullName ?? 'Faculty Member';
                if (hierarchy != null) {
                  await hierarchy.submitLeaveRequest(
                    facultyName: name,
                    leaveType: leaveType,
                    dateRange: rangeCtrl.text.trim(),
                    reason: reasonCtrl.text.trim().isEmpty
                        ? 'Personal request'
                        : reasonCtrl.text.trim(),
                  );
                } else {
                  setState(() {
                    _localLeaves.insert(0, {
                      'id': DateTime.now().millisecondsSinceEpoch,
                      'faculty_name': name,
                      'leave_type': leaveType,
                      'date_range': rangeCtrl.text.trim(),
                      'reason': reasonCtrl.text.trim(),
                      'status': 'pending',
                    });
                  });
                }
                if (mounted) {
                  Navigator.pop(ctx);
                  EduFlowToast.showSuccess(context, 'Leave request submitted.');
                }
              },
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
  }

  // ---- Module 2: Payroll & Salary ----
  Widget _buildPayrollModule(
    AuthProvider auth,
    HierarchyProvider? hierarchy,
    List<FacultyCrossWingProfile> faculty,
  ) {
    final currency = auth.org?.currency ?? 'INR';
    final claims = hierarchy?.reimbursements ?? _localClaims;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: Text(
                'Monthly Payroll & Pay Slips',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5),
              ),
            ),
            OutlinedButton.icon(
              onPressed: () => _openReimbursementSheet(auth, hierarchy),
              icon: const Icon(Icons.receipt_outlined, size: 16),
              label: const Text('New Claim'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (faculty.isEmpty)
          const EduFlowCard(
            child: Text('No faculty profiles available for payroll preview.'),
          )
        else
          ...faculty.map((p) {
            final pay = HierarchyAdapter.computePayrollPreview(p);
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: EduFlowCard(
                onTap: () => _showPaySlipModal(pay, currency),
                child: Row(
                  children: [
                    CircleAvatar(
                      backgroundColor: const Color(0xFFE0E7FF),
                      child: Text(
                        p.fullName.isNotEmpty ? p.fullName[0] : 'F',
                        style: const TextStyle(
                            color: TierPalette.staffIndigo,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p.fullName,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 14)),
                          Text(pay.payBasisLabel,
                              style: TextStyle(
                                  fontSize: 11.5, color: Colors.grey.shade600)),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '$currency ${pay.netPay.toStringAsFixed(0)}',
                          style: TierPalette.tabular(
                            const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: Color(0xFF10B981),
                            ),
                          ),
                        ),
                        const Text('Tap for slip',
                            style: TextStyle(
                                fontSize: 10.5,
                                color: AppConstants.primaryIndigo)),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
        if (claims.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text('Reimbursements & Claims',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 8),
          ...claims.map((c) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: EduFlowCard(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '${c['staff_name']} · ${c['category']} (${c['note']})',
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 13),
                        ),
                      ),
                      Text(
                        '$currency ${c['amount']}',
                        style: TierPalette.tabular(
                          const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
              )),
        ],
      ],
    );
  }

  void _showPaySlipModal(PayrollPreview pay, String currency) {
    showEduFlowModal(
      context: context,
      builder: (ctx) => EduFlowFormSheet(
        title: 'Monthly Pay Slip',
        subtitle: '${pay.profile.fullName} · ${pay.profile.employeeCode}',
        icon: Icons.payments_rounded,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _slipRow('Pay Basis', pay.payBasisLabel),
            const Divider(),
            _slipRow(
                'Basic Salary (50%)', '$currency ${pay.basicPay.toStringAsFixed(0)}'),
            _slipRow('HRA (25%)', '$currency ${pay.hra.toStringAsFixed(0)}'),
            _slipRow('Academic Allowance (25%)',
                '$currency ${pay.allowances.toStringAsFixed(0)}'),
            _slipRow('Gross Monthly',
                '$currency ${pay.grossMonthly.toStringAsFixed(0)}'),
            _slipRow('Tax / TDS Deduction',
                '- $currency ${pay.taxDeduction.toStringAsFixed(0)}'),
            const Divider(),
            _slipRow(
                'Net Payable', '$currency ${pay.netPay.toStringAsFixed(0)}',
                bold: true),
          ],
        ),
        actions: [
          FilledButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  Widget _slipRow(String k, String v, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k,
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: bold ? FontWeight.bold : FontWeight.w500)),
          Text(
            v,
            style: TierPalette.tabular(
              TextStyle(
                fontSize: bold ? 15 : 13,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openReimbursementSheet(
      AuthProvider auth, HierarchyProvider? hierarchy) async {
    final catCtrl = TextEditingController(text: 'Lab Consumables');
    final amtCtrl = TextEditingController();
    final noteCtrl = TextEditingController();
    await showEduFlowModal<void>(
      context: context,
      builder: (ctx) => EduFlowFormSheet(
        title: 'Submit Reimbursement Claim',
        icon: Icons.receipt_long_rounded,
        body: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
                controller: catCtrl,
                decoration: const InputDecoration(labelText: 'Expense Category')),
            const SizedBox(height: 12),
            TextField(
              controller: amtCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Amount'),
            ),
            const SizedBox(height: 12),
            TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(labelText: 'Notes')),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final amt = double.tryParse(amtCtrl.text.trim()) ?? 0.0;
              if (amt <= 0) return;
              final name = auth.user?.fullName ?? 'Staff';
              if (hierarchy != null) {
                await hierarchy.addReimbursement(
                  staffName: name,
                  category: catCtrl.text.trim(),
                  amount: amt,
                  note: noteCtrl.text.trim(),
                );
              } else {
                setState(() {
                  _localClaims.insert(0, {
                    'id': DateTime.now().millisecondsSinceEpoch,
                    'staff_name': name,
                    'category': catCtrl.text.trim(),
                    'amount': amt,
                    'note': noteCtrl.text.trim(),
                  });
                });
              }
              if (mounted) {
                Navigator.pop(ctx);
                EduFlowToast.showSuccess(context, 'Claim recorded.');
              }
            },
            child: const Text('Submit Claim'),
          ),
        ],
      ),
    );
  }

  // ---- Module 3: Lesson Planning & Syllabus ----
  Widget _buildLessonPlansModule(HierarchyProvider? hierarchy) {
    final progressMap = hierarchy?.syllabusProgress ?? _localSyllabus;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Syllabus Progress & Lesson Planning',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5)),
        const SizedBox(height: 10),
        if (_subjects.isEmpty)
          const EduFlowCard(
            child: Text('No subjects found. Create subjects in Classes & Subjects.'),
          )
        else
          ..._subjects.map((raw) {
            final sub = Map<String, dynamic>.from(raw as Map);
            final key = '${sub['id']}';
            final pct = progressMap[key] ?? 0.35;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: EduFlowCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${sub['name']}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14.5)),
                              Text(
                                '${sub['class_name'] ?? 'General'} · Faculty: ${sub['teacher_name'] ?? 'Unassigned'}',
                                style: TextStyle(
                                    fontSize: 12, color: Colors.grey.shade600),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${(pct * 100).round()}%',
                          style: TierPalette.tabular(
                            const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: AppConstants.primaryIndigo,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if ((sub['syllabus_description'] ?? '').toString().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          '${sub['syllabus_description']}',
                          style: TextStyle(
                              fontSize: 12, color: Colors.grey.shade600),
                        ),
                      ),
                    Slider(
                      value: pct,
                      divisions: 10,
                      onChanged: (v) async {
                        if (hierarchy != null) {
                          await hierarchy.setSyllabusProgress(key, v);
                        } else {
                          setState(() => _localSyllabus[key] = v);
                        }
                      },
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  // ---- Module 4: Automated Absent-Teacher Substitution Engine ----
  Widget _buildSubstitutionModule(
    HierarchyProvider? hierarchy,
    List<FacultyCrossWingProfile> faculty,
  ) {
    final subLogs = hierarchy?.substitutionLogs ?? _localSubs;
    final teacherSlots = _timetableSlots
        .whereType<Map>()
        .where((s) =>
            HierarchyAdapter.asInt(s['teacher_id']) == _absentTeacherUserId &&
            HierarchyAdapter.asInt(s['day_of_week']) == _subDay)
        .toList();

    Map<String, dynamic>? selectedSlot;
    if (teacherSlots.isNotEmpty) {
      final found = teacherSlots.where(
        (s) => HierarchyAdapter.asInt(s['id']) == _selectedSlotId,
      );
      selectedSlot = Map<String, dynamic>.from(
          found.isNotEmpty ? found.first : teacherSlots.first);
    }

    final absentProfile = faculty.where((f) => f.userId == _absentTeacherUserId);
    final absentName =
        absentProfile.isNotEmpty ? absentProfile.first.fullName : 'Lecturer';

    final candidates = selectedSlot != null && _absentTeacherUserId != null
        ? HierarchyAdapter.findSubstituteCandidates(
            allFaculty: faculty,
            allTimetableSlots: _timetableSlots,
            absentTeacherUserId: _absentTeacherUserId!,
            dayOfWeek: _subDay,
            startTime: HierarchyAdapter.asStr(selectedSlot['start_time'], '09:00'),
            endTime: HierarchyAdapter.asStr(selectedSlot['end_time'], '09:45'),
            subjectName: selectedSlot['subject_name']?.toString(),
            departmentName:
                absentProfile.isNotEmpty ? absentProfile.first.departmentName : null,
          )
        : <SubstituteCandidate>[];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        EduFlowCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Automated Conflict-Free Substitute Matcher',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
              const SizedBox(height: 4),
              Text(
                'Checks timetable availability across Primary, Secondary & Higher Ed wings before assigning cover.',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 12),
              if (_teachers.isNotEmpty)
                DropdownButtonFormField<int>(
                  value: _teachers.any((t) =>
                          HierarchyAdapter.asInt(t['user_id'] ?? t['id']) ==
                          _absentTeacherUserId)
                      ? _absentTeacherUserId
                      : null,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Absent Lecturer'),
                  items: _teachers
                      .map((t) => DropdownMenuItem<int>(
                            value:
                                HierarchyAdapter.asInt(t['user_id'] ?? t['id']),
                            child: Text('${t['full_name']}'),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() {
                    _absentTeacherUserId = v;
                    _selectedSlotId = null;
                  }),
                ),
              const SizedBox(height: 12),
              EduFlowFilterTabs<int>(
                items: List.generate(_dayNames.length, (i) => i),
                selectedItem: _subDay,
                labelBuilder: (i) => _dayNames[i],
                onSelected: (d) => setState(() {
                  _subDay = d;
                  _selectedSlotId = null;
                }),
              ),
              const SizedBox(height: 12),
              if (teacherSlots.isEmpty)
                Text(
                  '$absentName has no scheduled periods on ${_dayNames[_subDay]}.',
                  style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600),
                )
              else
                DropdownButtonFormField<int>(
                  value: HierarchyAdapter.asInt(selectedSlot?['id']),
                  isExpanded: true,
                  decoration:
                      const InputDecoration(labelText: 'Period Requiring Cover'),
                  items: teacherSlots
                      .map((s) => DropdownMenuItem<int>(
                            value: HierarchyAdapter.asInt(s['id']),
                            child: Text(
                              'P${s['period_number']} (${s['start_time']}–${s['end_time']}) · ${s['subject_name'] ?? 'Class'}',
                            ),
                          ))
                      .toList(),
                  onChanged: (v) => setState(() => _selectedSlotId = v),
                ),
            ],
          ),
        ),
        if (candidates.isNotEmpty && selectedSlot != null) ...[
          const SizedBox(height: 14),
          const Text('Ranked Available Substitutes',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 8),
          ...candidates.take(6).map((c) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: EduFlowCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(c.profile.fullName,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14)),
                                ),
                                c.isFree
                                    ? EduFlowStatusBadge.active(
                                        label: 'FREE', showArrow: false)
                                    : EduFlowStatusBadge.pending(
                                        label: 'CONFLICT', showArrow: false),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(c.matchReason,
                                style: TextStyle(
                                    fontSize: 12, color: Colors.grey.shade600)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: c.isFree
                            ? () async {
                                final subName =
                                    '${selectedSlot!['subject_name'] ?? 'Period'}';
                                final window =
                                    '${selectedSlot['start_time']}–${selectedSlot['end_time']}';
                                if (hierarchy != null) {
                                  await hierarchy.logSubstitution(
                                    absentTeacher: absentName,
                                    substituteTeacher: c.profile.fullName,
                                    className:
                                        'Class #${selectedSlot['class_id']}',
                                    subjectName: subName,
                                    dayLabel: _dayNames[_subDay],
                                    timeWindow: window,
                                  );
                                } else {
                                  setState(() {
                                    _localSubs.insert(0, {
                                      'absent_teacher': absentName,
                                      'substitute_teacher': c.profile.fullName,
                                      'subject_name': subName,
                                      'day': _dayNames[_subDay],
                                      'time': window,
                                    });
                                  });
                                }
                                try {
                                  await ApiService().post('/chat/messages', {
                                    'channel': 'teachers',
                                    'message':
                                        'Cover Assigned: ${c.profile.fullName} will cover $subName ($window on ${_dayNames[_subDay]}) for $absentName.',
                                  });
                                } catch (_) {}
                                if (mounted) {
                                  EduFlowToast.showSuccess(
                                    context,
                                    'Assigned ${c.profile.fullName} as cover.',
                                  );
                                }
                              }
                            : null,
                        child: const Text('Assign Cover'),
                      ),
                    ],
                  ),
                ),
              )),
        ],
        if (subLogs.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text('Recent Substitution Log',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
          const SizedBox(height: 8),
          ...subLogs.take(5).map((log) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: EduFlowCard(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    '${log['substitute_teacher']} covered ${log['subject_name']} (${log['day']} ${log['time']}) for ${log['absent_teacher']}',
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              )),
        ],
      ],
    );
  }

  // ---- Module 5: Tasks, Duties & Appraisals ----
  Widget _buildDutiesAppraisalsModule(
    HierarchyProvider? hierarchy,
    List<FacultyCrossWingProfile> faculty,
  ) {
    final duties = hierarchy?.dutyAllocations ?? _localDuties;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: Text('Exam Invigilation & Event Duties',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5)),
            ),
            FilledButton.icon(
              onPressed: () => _openDutySheet(hierarchy, faculty),
              icon: const Icon(Icons.add_task_rounded, size: 17),
              label: const Text('Assign Duty'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (duties.isEmpty)
          const EduFlowCard(
            child: Text('No duties assigned yet. Tap Assign Duty to allocate invigilators.'),
          )
        else
          ...duties.map((d) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: EduFlowCard(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      const Icon(Icons.assignment_ind_rounded,
                          color: TierPalette.staffIndigo),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${d['duty_title']}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 14)),
                            Text(
                                '${d['faculty_name']} · ${d['schedule_label']}',
                                style: TextStyle(
                                    fontSize: 12, color: Colors.grey.shade600)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              )),
        const SizedBox(height: 16),
        const Text('Faculty Appraisal & Workload Index',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15.5)),
        const SizedBox(height: 8),
        ...faculty.map((p) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: EduFlowCard(
                padding: const EdgeInsets.all(14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(p.fullName,
                              style: const TextStyle(
                                  fontWeight: FontWeight.bold, fontSize: 13.5)),
                          Text(
                            '${p.wingsTaught.length} wing(s) · ${p.subjectNames.length} subject(s)',
                            style: TextStyle(
                                fontSize: 12, color: Colors.grey.shade600),
                          ),
                        ],
                      ),
                    ),
                    EduFlowStatusBadge.active(
                      label: '${p.utilizationPct.toStringAsFixed(0)}% LOAD',
                      showArrow: false,
                    ),
                  ],
                ),
              ),
            )),
      ],
    );
  }

  Future<void> _openDutySheet(
    HierarchyProvider? hierarchy,
    List<FacultyCrossWingProfile> faculty,
  ) async {
    int selectedUserId = faculty.isNotEmpty ? faculty.first.userId : 0;
    String selectedFac =
        faculty.isNotEmpty ? faculty.first.fullName : 'Senior Faculty';
    final dutyCtrl = TextEditingController(
      text: _exams.isNotEmpty
          ? 'Invigilation: ${_exams.first['name']}'
          : 'Morning Assembly & Gate Duty',
    );
    final schedCtrl = TextEditingController(text: 'Mon 09:00 AM · Hall A');

    await showEduFlowModal<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => EduFlowFormSheet(
          title: 'Allocate Faculty Duty',
          icon: Icons.assignment_turned_in_rounded,
          body: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (faculty.isNotEmpty)
                DropdownButtonFormField<int>(
                  value: selectedUserId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Faculty Member'),
                  items: faculty
                      .map((f) => DropdownMenuItem<int>(
                          value: f.userId, child: Text(f.fullName)))
                      .toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    final match = faculty.firstWhere((f) => f.userId == v);
                    setModal(() {
                      selectedUserId = v;
                      selectedFac = match.fullName;
                    });
                  },
                ),
              const SizedBox(height: 12),
              TextField(
                  controller: dutyCtrl,
                  decoration: const InputDecoration(labelText: 'Duty Title')),
              const SizedBox(height: 12),
              TextField(
                  controller: schedCtrl,
                  decoration: const InputDecoration(labelText: 'Schedule & Room')),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (hierarchy != null) {
                  await hierarchy.addDutyAllocation(
                    facultyName: selectedFac,
                    dutyTitle: dutyCtrl.text.trim(),
                    scheduleLabel: schedCtrl.text.trim(),
                  );
                } else {
                  setState(() {
                    _localDuties.insert(0, {
                      'id': DateTime.now().millisecondsSinceEpoch,
                      'faculty_name': selectedFac,
                      'duty_title': dutyCtrl.text.trim(),
                      'schedule_label': schedCtrl.text.trim(),
                    });
                  });
                }
                if (mounted) {
                  Navigator.pop(ctx);
                  EduFlowToast.showSuccess(context, 'Duty allocated.');
                }
              },
              child: const Text('Save Duty'),
            ),
          ],
        ),
      ),
    );
  }

  String _hhmmNow() {
    final now = DateTime.now();
    return '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
  }
}
