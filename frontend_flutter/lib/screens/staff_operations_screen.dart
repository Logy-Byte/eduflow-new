import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
import '../core/friendly_error.dart';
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
  List<dynamic> _assignments = [];
  List<dynamic> _classes = [];
  List<dynamic> _timetableSlots = [];
  List<dynamic> _workload = [];
  List<dynamic> _exams = [];
  List<dynamic> _staffDirectory = [];
  List<dynamic> _staffAttendanceLogs = [];
  List<dynamic> _salaryStructures = [];
  List<dynamic> _payslips = [];
  List<dynamic> _leavePolicies = [];
  List<dynamic> _apiLeaves = [];
  Map<String, dynamic>? _leaveBalances;
  String _payrollMonth =
      '${DateTime.now().year}-${DateTime.now().month.toString().padLeft(2, '0')}';

  // Fallback local storage when mounted without HierarchyProvider in isolated tests
  String? _localBiometricSyncedAt;
  final List<Map<String, dynamic>> _localPunches = [];
  final List<Map<String, dynamic>> _localLeaves = [];
  final List<Map<String, dynamic>> _localSubs = [];
  final Map<String, double> _localSyllabus = {};
  final Map<String, String> _localObjectives = {};
  final Map<String, List<String>> _localResources = {};
  final List<Map<String, dynamic>> _localDuties = [];
  final List<Map<String, dynamic>> _localClaims = [];
  final List<Map<String, dynamic>> _localAppraisals = [];
  final List<Map<String, dynamic>> _localSurveys = [];

  // Master-Detail & Engine selection controls
  int? _selectedPayrollUserId;
  int? _absentTeacherUserId;
  int _subDay = 0;
  int? _selectedSlotId;
  String _notificationChannel = 'chat_and_notice';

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
    'Sat',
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

  Future<Map<String, dynamic>?> _safeGetMap(String path) async {
    try {
      final res = await ApiService().get(path);
      return res is Map ? Map<String, dynamic>.from(res) : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    await HierarchyProvider.maybeOf(context, listen: false)?.ensureLocalLoaded();
    final results = await Future.wait<dynamic>([
      _safeGetList('/teachers'),
      _safeGetList('/shifts'),
      _safeGetList('/subjects'),
      _safeGetList('/classes'),
      _safeGetList('/timetable'),
      _safeGetList('/timetable/workload'),
      _safeGetList('/exams'),
      _safeGetList('/assignments'),
      _safeGetList('/staff-attendance/directory'),
      _safeGetList('/staff-attendance'),
      _safeGetList('/payroll/structures'),
      _safeGetList('/payroll/payslips'),
      _safeGetList('/leaves/policies'),
      _safeGetList('/leaves/requests'),
      _safeGetMap('/leaves/balances'),
    ]);
    if (!mounted) return;
    setState(() {
      _teachers = results[0] as List<dynamic>;
      _shifts = results[1] as List<dynamic>;
      _subjects = results[2] as List<dynamic>;
      _classes = results[3] as List<dynamic>;
      _timetableSlots = results[4] as List<dynamic>;
      _workload = results[5] as List<dynamic>;
      _exams = results[6] as List<dynamic>;
      _assignments = results[7] as List<dynamic>;
      _staffDirectory = results[8] as List<dynamic>;
      _staffAttendanceLogs = results[9] as List<dynamic>;
      _salaryStructures = results[10] as List<dynamic>;
      _payslips = results[11] as List<dynamic>;
      _leavePolicies = results[12] as List<dynamic>;
      _apiLeaves = results[13] as List<dynamic>;
      _leaveBalances = results[14] as Map<String, dynamic>?;
      if (_teachers.isNotEmpty) {
        final firstUid = HierarchyAdapter.asInt(
            _teachers.first['user_id'] ?? _teachers.first['id']);
        _absentTeacherUserId ??= firstUid;
        _selectedPayrollUserId ??= firstUid;
      } else if (_staffDirectory.isNotEmpty) {
        final firstUid = HierarchyAdapter.asInt(_staffDirectory.first['id']);
        _selectedPayrollUserId ??= firstUid;
      }
      _isLoading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final hierarchy = HierarchyProvider.maybeOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isDesktop = MediaQuery.of(context).size.width >= 1024;

    final facultyProfiles = HierarchyAdapter.buildCrossWingFaculty(
      teachers: _teachers,
      classes: _classes,
      subjects: _subjects,
      timetableSlots: _timetableSlots,
      workload: _workload,
      institutionType: auth.org?.institutionType,
    );

    if (facultyProfiles.isNotEmpty &&
        (_selectedPayrollUserId == null ||
            !facultyProfiles.any((f) => f.userId == _selectedPayrollUserId))) {
      _selectedPayrollUserId = facultyProfiles.first.userId;
    }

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
              padding: EdgeInsets.fromLTRB(
                  isDesktop ? 24 : 16, 8, isDesktop ? 24 : 16, 28),
              child: _buildActiveModule(
                auth: auth,
                hierarchy: hierarchy,
                facultyProfiles: facultyProfiles,
                isDark: isDark,
                isDesktop: isDesktop,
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
    required bool isDark,
    required bool isDesktop,
  }) {
    switch (_selectedModule) {
      case 0:
        return _buildAttendanceLeaveModule(auth, hierarchy, isDark);
      case 1:
        return _buildPayrollModule(
            auth, hierarchy, facultyProfiles, isDark, isDesktop);
      case 2:
        return _buildLessonPlansModule(auth, hierarchy, isDark);
      case 3:
        return _buildSubstitutionModule(
            auth, hierarchy, facultyProfiles, isDark, isDesktop);
      case 4:
      default:
        return _buildDutiesAppraisalsModule(
            hierarchy, facultyProfiles, isDark, isDesktop);
    }
  }

  // ---- Module 1: Staff Attendance & Leave (Biometric/App Check-in, Support Staff, Leave Workflow) ----
  Widget _buildAttendanceLeaveModule(
    AuthProvider auth,
    HierarchyProvider? hierarchy,
    bool isDark,
  ) {
    final punches = hierarchy?.attendancePunches ?? _localPunches;
    final staffLeaves = _apiLeaves.where((lv) {
      if (lv is! Map) return false;
      return (lv['applicant_type'] ?? 'teacher').toString() != 'student';
    }).toList();
    final leaves = staffLeaves.isNotEmpty
        ? staffLeaves
        : (hierarchy?.leaveRequests ?? _localLeaves);
    final bioSync = hierarchy?.biometricSyncedAt ?? _localBiometricSyncedAt;
    final staffName = auth.user?.fullName ?? 'Faculty Member';
    final canManageStaff = auth.hasPermission('teachers.manage');
    final canMarkStaff = auth.hasPermission('attendance.mark') || canManageStaff;
    final canApproveLeave = auth.hasPermission('leaves.approve_staff') ||
        auth.hasPermission('leaves.manage') ||
        canManageStaff;
    final balances = _leaveBalances?['balances'] is List
        ? (_leaveBalances!['balances'] as List)
        : const [];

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
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: TierPalette.softTint(
                          TierPalette.staffIndigo, isDark),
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
                        Text(
                          'Biometric & App Check-In Terminal',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                            color: TierPalette.textPrimary(isDark),
                          ),
                        ),
                        Text(
                          'Active Shift: ${_shifts.isNotEmpty ? _shifts.first['name'] : 'Morning Regular'} · ${bioSync != null ? 'Biometric synced at ${_formatIsoTime(bioSync)}' : 'Biometric terminal ready'}',
                          style: TextStyle(
                            fontSize: 12,
                            color: TierPalette.textSecondary(isDark),
                          ),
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
                      final shiftName = _shifts.isNotEmpty
                          ? '${_shifts.first['name']}'
                          : 'Morning Regular';
                      bool apiOk = false;
                      try {
                        await ApiService().post('/staff-attendance/check-in', {
                          'shift_name': shiftName,
                        });
                        apiOk = true;
                      } catch (_) {}
                      if (hierarchy != null) {
                        await hierarchy.recordStaffPunch(
                          staffName: staffName,
                          type: 'CHECK-IN',
                          shiftName: shiftName,
                          source: apiOk ? 'Live API Check-In' : 'App Check-In',
                        );
                      } else {
                        setState(() {
                          _localPunches.insert(0, {
                            'staff_name': staffName,
                            'type': 'CHECK-IN',
                            'shift_name': shiftName,
                            'source': 'App Check-In',
                            'timestamp': DateTime.now().toIso8601String(),
                          });
                        });
                      }
                      if (apiOk) await _loadData();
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
                      bool apiOk = false;
                      try {
                        await ApiService().post('/staff-attendance/check-out', {});
                        apiOk = true;
                      } catch (_) {}
                      if (hierarchy != null) {
                        await hierarchy.recordStaffPunch(
                          staffName: staffName,
                          type: 'CHECK-OUT',
                          source: apiOk ? 'Live API Check-Out' : 'App Check-Out',
                        );
                      } else {
                        setState(() {
                          _localPunches.insert(0, {
                            'staff_name': staffName,
                            'type': 'CHECK-OUT',
                            'shift_name': 'Regular Shift',
                            'source': 'App Check-Out',
                            'timestamp': DateTime.now().toIso8601String(),
                          });
                        });
                      }
                      if (apiOk) await _loadData();
                      if (mounted) {
                        EduFlowToast.showSuccess(
                            context, 'Checked out at ${_hhmmNow()}.');
                      }
                    },
                    icon: const Icon(Icons.logout_rounded, size: 17),
                    label: const Text('Check Out'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () async {
                      if (hierarchy != null) {
                        await hierarchy.recordBiometricSync();
                        await hierarchy.recordStaffPunch(
                          staffName: staffName,
                          type: 'BIOMETRIC SYNC',
                          source: 'Biometric Device',
                        );
                      } else {
                        setState(() {
                          _localBiometricSyncedAt =
                              DateTime.now().toIso8601String();
                          _localPunches.insert(0, {
                            'staff_name': staffName,
                            'type': 'BIOMETRIC SYNC',
                            'shift_name': 'Regular Shift',
                            'source': 'Biometric Device',
                            'timestamp': DateTime.now().toIso8601String(),
                          });
                        });
                      }
                      await _loadData();
                      if (mounted) {
                        EduFlowToast.showSuccess(
                            context, 'Biometric logs synchronized.');
                      }
                    },
                    icon: const Icon(Icons.sync_rounded, size: 17),
                    label: const Text('Sync Biometric'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _openLeaveRequestSheet(auth, hierarchy),
                    icon: const Icon(Icons.event_note_rounded, size: 17),
                    label: const Text('Apply Leave'),
                  ),
                  if (canManageStaff)
                    OutlinedButton.icon(
                      onPressed: _openSupportStaffSheet,
                      icon: const Icon(Icons.support_agent_rounded, size: 17),
                      label: const Text('Add Support Staff'),
                    ),
                  if (canMarkStaff && _staffDirectory.isNotEmpty)
                    OutlinedButton.icon(
                      onPressed: _openBatchStaffAttendanceSheet,
                      icon: const Icon(Icons.fact_check_outlined, size: 17),
                      label: const Text('Mark Staff Attendance'),
                    ),
                ],
              ),
              if (punches.isNotEmpty || _staffAttendanceLogs.isNotEmpty) ...[
                const SizedBox(height: 14),
                Divider(height: 1, color: TierPalette.hairlineBorder(isDark)),
                const SizedBox(height: 10),
                ..._staffAttendanceLogs.take(5).map((r) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              '${r['staff_name'] ?? 'Staff'} · ${(r['staff_category'] ?? 'teaching').toString().toUpperCase()} · ${(r['status'] ?? 'present').toString().toUpperCase()}',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 12.5,
                                color: TierPalette.textPrimary(isDark),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${r['date'] ?? ''} (${(r['total_hours'] ?? 0).toString()}h)',
                            style: TierPalette.tabular(
                              TextStyle(
                                fontSize: 12,
                                color: TierPalette.textSecondary(isDark),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )),
                ...punches.take(3).map((p) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              '${p['staff_name']} · ${p['type']} (${p['source'] ?? 'App Check-In'})',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 12.5,
                                color: TierPalette.textPrimary(isDark),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _formatIsoTime('${p['timestamp']}'),
                            style: TierPalette.tabular(
                              TextStyle(
                                fontSize: 12,
                                color: TierPalette.textSecondary(isDark),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )),
              ],
            ],
          ),
        ),
        if (_staffDirectory.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            'Teaching & Support Staff Roster (${_staffDirectory.length})',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15,
              color: TierPalette.textPrimary(isDark),
            ),
          ),
          const SizedBox(height: 8),
          EduFlowCard(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _staffDirectory.take(12).map((s) {
                final isSupport = s['staff_category'] == 'support';
                return Chip(
                  avatar: Icon(
                    isSupport ? Icons.engineering_rounded : Icons.school_rounded,
                    size: 16,
                    color: isSupport ? TierPalette.orgTeal : TierPalette.staffIndigo,
                  ),
                  label: Text('${s['full_name']} (${s['role_name'] ?? s['staff_category']})',
                      style: const TextStyle(fontSize: 12)),
                );
              }).toList(),
            ),
          ),
        ],
        const SizedBox(height: 14),
        Text(
          'Shifts & Duty Roster',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 15,
            color: TierPalette.textPrimary(isDark),
          ),
        ),
        const SizedBox(height: 8),
        if (_shifts.isEmpty)
          const EduFlowCard(
            child:
                Text('No shifts configured yet. Configure shifts in Settings.'),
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
                            Text(
                              '${sh['name']}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: TierPalette.textPrimary(isDark),
                              ),
                            ),
                            Text(
                              '${sh['start_time']} – ${sh['end_time']} · ${(sh['shift_type'] ?? 'regular').toString().toUpperCase()}',
                              style: TextStyle(
                                fontSize: 12,
                                color: TierPalette.textSecondary(isDark),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              )),
        const SizedBox(height: 14),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Leave Request & Approval Queue',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                  color: TierPalette.textPrimary(isDark),
                ),
              ),
            ),
            if (auth.hasPermission('leaves.manage'))
              TextButton.icon(
                onPressed: _openLeavePolicySheet,
                icon: const Icon(Icons.tune_rounded, size: 16),
                label: const Text('Leave Policy'),
              ),
          ],
        ),
        if (balances.isNotEmpty) ...[
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: balances.map((b) {
              return Chip(
                label: Text(
                  '${b['code']}: ${b['remaining']} / ${b['annual_quota']} left',
                  style: const TextStyle(fontSize: 11.5),
                ),
              );
            }).toList(),
          ),
        ],
        const SizedBox(height: 8),
        if (leaves.isEmpty)
          const EduFlowCard(
            child: Text('No pending leave applications.'),
          )
        else
          ...leaves.map((lv) {
            final status = (lv['status'] ?? 'pending').toString();
            final isApiLeave = lv.containsKey('start_date');
            final titleName =
                lv['applicant_name'] ?? lv['faculty_name'] ?? 'Staff';
            final dateText = isApiLeave
                ? '${lv['start_date']} to ${lv['end_date']} (${lv['total_days']}d · Step ${lv['current_step']}/${lv['required_steps']})'
                : '${lv['date_range']}';
            final canAct = (status == 'pending' || status == 'in_review') &&
                canApproveLeave;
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
                            '$titleName · ${lv['leave_type']}',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                              color: TierPalette.textPrimary(isDark),
                            ),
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
                    Text(
                      '$dateText — ${lv['reason']}',
                      style: TextStyle(
                        fontSize: 12,
                        color: TierPalette.textSecondary(isDark),
                      ),
                    ),
                    if (canAct) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: [
                          if (isApiLeave &&
                              (lv['required_steps'] ?? 1) == 2 &&
                              (lv['current_step'] ?? 1) == 1)
                            TextButton.icon(
                              onPressed: () =>
                                  _actOnStaffLeave(lv['id'] as int, 'forward'),
                              icon: const Icon(Icons.forward_rounded, size: 16),
                              label: const Text('Forward'),
                            ),
                          TextButton.icon(
                            onPressed: () async {
                              if (isApiLeave) {
                                await _actOnStaffLeave(
                                    lv['id'] as int, 'approve');
                              } else if (hierarchy != null) {
                                await hierarchy.updateLeaveStatus(
                                    lv['id'] as int, 'approved');
                              } else {
                                setState(() => lv['status'] = 'approved');
                              }
                            },
                            icon: const Icon(Icons.check_rounded, size: 16),
                            label: const Text('Approve'),
                          ),
                          TextButton.icon(
                            onPressed: () async {
                              if (isApiLeave) {
                                await _actOnStaffLeave(
                                    lv['id'] as int, 'reject');
                              } else if (hierarchy != null) {
                                await hierarchy.updateLeaveStatus(
                                    lv['id'] as int, 'rejected');
                              } else {
                                setState(() => lv['status'] = 'rejected');
                              }
                            },
                            icon: const Icon(Icons.close_rounded, size: 16),
                            label: const Text('Reject'),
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

  Future<void> _actOnStaffLeave(int leaveId, String action) async {
    try {
      await ApiService().post('/leaves/requests/$leaveId/action', {
        'action': action,
        'remarks': 'Processed via Staff Operations',
      });
      await _loadData();
      if (mounted) {
        EduFlowToast.showSuccess(context, 'Leave $action processed.');
      }
    } catch (e) {
      if (mounted) EduFlowToast.showError(context, friendlyError(e));
    }
  }

  Future<void> _openSupportStaffSheet() async {
    final nameCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController(text: 'Welcome@123');
    final phoneCtrl = TextEditingController();
    final desigCtrl = TextEditingController(text: 'Support Staff');
    String roleKey = 'support_staff';
    await showEduFlowModal<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => EduFlowFormSheet(
          title: 'Onboard Support Staff',
          icon: Icons.support_agent_rounded,
          body: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Full Name *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: emailCtrl,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Work Email *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: passCtrl,
                obscureText: true,
                decoration:
                    const InputDecoration(labelText: 'Initial Password *'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: phoneCtrl,
                decoration: const InputDecoration(labelText: 'Phone'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: roleKey,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Role'),
                items: const [
                  DropdownMenuItem(
                      value: 'support_staff', child: Text('Support Staff')),
                  DropdownMenuItem(
                      value: 'accountant', child: Text('Accountant / Bursar')),
                  DropdownMenuItem(
                      value: 'librarian', child: Text('Librarian')),
                ],
                onChanged: (v) =>
                    setModal(() => roleKey = v ?? 'support_staff'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: desigCtrl,
                decoration: const InputDecoration(labelText: 'Designation'),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                try {
                  await ApiService().post('/staff-attendance/support-staff', {
                    'full_name': nameCtrl.text.trim(),
                    'email': emailCtrl.text.trim(),
                    'password': passCtrl.text.trim(),
                    'phone': phoneCtrl.text.trim().isEmpty
                        ? null
                        : phoneCtrl.text.trim(),
                    'role_key': roleKey,
                    'designation': desigCtrl.text.trim(),
                  });
                  if (mounted) {
                    Navigator.pop(ctx);
                    EduFlowToast.showSuccess(
                        context, 'Support staff account created.');
                    await _loadData();
                  }
                } catch (e) {
                  if (mounted) {
                    EduFlowToast.showError(context, friendlyError(e));
                  }
                }
              },
              child: const Text('Create Staff'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openBatchStaffAttendanceSheet() async {
    final statusMap = <int, String>{
      for (final s in _staffDirectory)
        if (s is Map && s['id'] != null) s['id'] as int: 'present',
    };
    final today = DateTime.now().toIso8601String().split('T').first;
    await showEduFlowModal<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => EduFlowFormSheet(
          title: 'Batch Mark Staff Attendance ($today)',
          icon: Icons.fact_check_rounded,
          body: SizedBox(
            height: 320,
            width: 460,
            child: ListView(
              children: _staffDirectory.whereType<Map>().map((s) {
                final uid = s['id'] as int;
                return ListTile(
                  dense: true,
                  title: Text('${s['full_name']}'),
                  subtitle: Text('${s['staff_category']} · ${s['role_name']}'),
                  trailing: DropdownButton<String>(
                    value: statusMap[uid] ?? 'present',
                    items: const [
                      DropdownMenuItem(value: 'present', child: Text('Present')),
                      DropdownMenuItem(value: 'absent', child: Text('Absent')),
                      DropdownMenuItem(
                          value: 'half_day', child: Text('Half Day')),
                      DropdownMenuItem(value: 'late', child: Text('Late')),
                      DropdownMenuItem(value: 'on_duty', child: Text('On Duty')),
                    ],
                    onChanged: (v) {
                      if (v != null) setModal(() => statusMap[uid] = v);
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                try {
                  await ApiService().post('/staff-attendance/batch', {
                    'att_date': today,
                    'items': statusMap.entries
                        .map((e) => {'user_id': e.key, 'status': e.value})
                        .toList(),
                  });
                  if (mounted) {
                    Navigator.pop(ctx);
                    EduFlowToast.showSuccess(
                        context, 'Staff attendance recorded.');
                    await _loadData();
                  }
                } catch (e) {
                  if (mounted) {
                    EduFlowToast.showError(context, friendlyError(e));
                  }
                }
              },
              child: const Text('Save Attendance'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openLeavePolicySheet() async {
    final nameCtrl = TextEditingController(text: 'Casual Leave');
    final codeCtrl = TextEditingController(text: 'CL');
    final quotaCtrl = TextEditingController(text: '12');
    String appliesTo = 'all';
    int levels = 1;
    await showEduFlowModal<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => EduFlowFormSheet(
          title: 'Create Leave Policy',
          icon: Icons.tune_rounded,
          body: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Policy Name'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: codeCtrl,
                decoration: const InputDecoration(labelText: 'Code (e.g. CL, SL)'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: quotaCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Annual Quota Days'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: appliesTo,
                decoration: const InputDecoration(labelText: 'Applies To'),
                items: const [
                  DropdownMenuItem(value: 'all', child: Text('All')),
                  DropdownMenuItem(value: 'staff', child: Text('Staff Only')),
                  DropdownMenuItem(value: 'student', child: Text('Students Only')),
                ],
                onChanged: (v) => setModal(() => appliesTo = v ?? 'all'),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                value: levels,
                decoration:
                    const InputDecoration(labelText: 'Approval Workflow Steps'),
                items: const [
                  DropdownMenuItem(value: 1, child: Text('1-Step Direct')),
                  DropdownMenuItem(
                      value: 2, child: Text('2-Step (Forward + Final)')),
                ],
                onChanged: (v) => setModal(() => levels = v ?? 1),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                try {
                  await ApiService().post('/leaves/policies', {
                    'name': nameCtrl.text.trim(),
                    'code': codeCtrl.text.trim().toUpperCase(),
                    'applies_to': appliesTo,
                    'annual_quota': int.tryParse(quotaCtrl.text.trim()) ?? 12,
                    'requires_approval_levels': levels,
                    'is_paid': true,
                  });
                  if (mounted) {
                    Navigator.pop(ctx);
                    EduFlowToast.showSuccess(context, 'Leave policy saved.');
                    await _loadData();
                  }
                } catch (e) {
                  if (mounted) {
                    EduFlowToast.showError(context, friendlyError(e));
                  }
                }
              },
              child: const Text('Create Policy'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openLeaveRequestSheet(
      AuthProvider auth, HierarchyProvider? hierarchy) async {
    final today = DateTime.now().toIso8601String().split('T').first;
    final startCtrl = TextEditingController(text: today);
    final endCtrl = TextEditingController(text: today);
    final reasonCtrl = TextEditingController();
    String leaveCode = _leavePolicies.isNotEmpty
        ? '${_leavePolicies.first['code']}'
        : 'CL';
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
                value: leaveCode,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Leave Category'),
                items: (_leavePolicies.isNotEmpty
                        ? _leavePolicies
                            .map((p) => DropdownMenuItem<String>(
                                  value: '${p['code']}',
                                  child: Text('${p['name']} (${p['code']})'),
                                ))
                            .toList()
                        : const [
                            DropdownMenuItem(
                                value: 'CL', child: Text('Casual Leave (CL)')),
                            DropdownMenuItem(
                                value: 'ML', child: Text('Medical Leave (ML)')),
                            DropdownMenuItem(
                                value: 'OD', child: Text('Academic Duty (OD)')),
                          ]),
                onChanged: (v) => setModal(() => leaveCode = v ?? 'CL'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: startCtrl,
                decoration:
                    const InputDecoration(labelText: 'Start Date (YYYY-MM-DD)'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: endCtrl,
                decoration:
                    const InputDecoration(labelText: 'End Date (YYYY-MM-DD)'),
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
                final reasonText = reasonCtrl.text.trim().isEmpty
                    ? 'Personal request'
                    : reasonCtrl.text.trim();
                bool apiOk = false;
                try {
                  await ApiService().post('/leaves/requests', {
                    'leave_type': leaveCode,
                    'start_date': startCtrl.text.trim(),
                    'end_date': endCtrl.text.trim(),
                    'reason': reasonText,
                  });
                  apiOk = true;
                } catch (_) {}
                if (!apiOk) {
                  if (hierarchy != null) {
                    await hierarchy.submitLeaveRequest(
                      facultyName: name,
                      leaveType: leaveCode,
                      dateRange: '${startCtrl.text.trim()} to ${endCtrl.text.trim()}',
                      reason: reasonText,
                    );
                  } else {
                    setState(() {
                      _localLeaves.insert(0, {
                        'id': DateTime.now().millisecondsSinceEpoch,
                        'faculty_name': name,
                        'leave_type': leaveCode,
                        'date_range':
                            '${startCtrl.text.trim()} to ${endCtrl.text.trim()}',
                        'reason': reasonText,
                        'status': 'pending',
                      });
                    });
                  }
                } else {
                  await _loadData();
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

  // ---- Module 2: Payroll & Salary (Desktop Master-Detail, Itemized Taxes, Reimbursements) ----
  Widget _buildPayrollModule(
    AuthProvider auth,
    HierarchyProvider? hierarchy,
    List<FacultyCrossWingProfile> faculty,
    bool isDark,
    bool isDesktop,
  ) {
    final currency = auth.org?.currency ?? 'INR';
    final claims = hierarchy?.reimbursements ?? _localClaims;

    FacultyCrossWingProfile? selectedProfile;
    if (faculty.isNotEmpty) {
      final matches = faculty.where((f) => f.userId == _selectedPayrollUserId);
      selectedProfile = matches.isNotEmpty ? matches.first : faculty.first;
    }

    final canManagePayroll = auth.hasPermission('payroll.manage') ||
        auth.hasPermission('teachers.manage');
    final canApprovePayroll = auth.hasPermission('payroll.approve') ||
        auth.hasPermission('teachers.manage');

    final rosterSection = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'Monthly Payroll & Pay Slips ($_payrollMonth)',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15.5,
                color: TierPalette.textPrimary(isDark),
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (canManagePayroll) ...[
                  FilledButton.icon(
                    onPressed: _openGeneratePayrollSheet,
                    icon: const Icon(Icons.play_arrow_rounded, size: 17),
                    label: const Text('Run Payroll'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _openSalaryStructureSheet(
                        selectedProfile?.userId ?? _selectedPayrollUserId),
                    icon: const Icon(Icons.account_balance_wallet_outlined,
                        size: 16),
                    label: const Text('Set Salary'),
                  ),
                ],
                OutlinedButton.icon(
                  onPressed: () => _openReimbursementSheet(auth, hierarchy),
                  icon: const Icon(Icons.receipt_outlined, size: 16),
                  label: const Text('New Claim'),
                ),
              ],
            ),
          ],
        ),
        if (_payslips.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Generated Payslips (${_payslips.length})',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 14,
              color: TierPalette.textSecondary(isDark),
            ),
          ),
          const SizedBox(height: 6),
          ..._payslips.map((ps) {
            final status = (ps['status'] ?? 'draft').toString();
            final pid = ps['id'] as int;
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
                            '${ps['staff_name'] ?? 'Staff'} · ${ps['month']} (${(ps['staff_category'] ?? 'teaching').toString().toUpperCase()})',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                              color: TierPalette.textPrimary(isDark),
                            ),
                          ),
                        ),
                        Text(
                          '$currency ${ps['net_salary']}',
                          style: TierPalette.tabular(
                            const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14,
                              color: Color(0xFF10B981),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Present: ${ps['present_days']}/${ps['working_days']}d · Unpaid Leave: ${ps['unpaid_leave_days']}d · Leave Deduction: $currency ${ps['leave_deduction']} · Status: ${status.toUpperCase()}',
                      style: TextStyle(
                        fontSize: 12,
                        color: TierPalette.textSecondary(isDark),
                      ),
                    ),
                    if (canApprovePayroll && status != 'paid') ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          if (status == 'draft')
                            TextButton.icon(
                              onPressed: () => _approvePayslip(pid),
                              icon: const Icon(Icons.verified_outlined, size: 16),
                              label: const Text('Approve'),
                            ),
                          TextButton.icon(
                            onPressed: () => _payPayslipDialog(pid),
                            icon: const Icon(Icons.payments_outlined, size: 16),
                            label: const Text('Disburse / Mark Paid'),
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
        if (_salaryStructures.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Configured Salary Structures (${_salaryStructures.length})',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 14,
              color: TierPalette.textSecondary(isDark),
            ),
          ),
          const SizedBox(height: 6),
          ..._salaryStructures.map((st) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: EduFlowCard(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '${st['staff_name']} (${st['designation'] ?? st['staff_category']}) · Net: $currency ${st['net_monthly']}',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                            color: TierPalette.textPrimary(isDark),
                          ),
                        ),
                      ),
                      if (canManagePayroll)
                        TextButton(
                          onPressed: () => _openSalaryStructureSheet(
                              st['user_id'] as int?, existing: st),
                          child: const Text('Edit'),
                        ),
                    ],
                  ),
                ),
              )),
        ],
        const SizedBox(height: 10),
        if (faculty.isEmpty)
          const EduFlowCard(
            child: Text('No faculty profiles available for payroll preview.'),
          )
        else
          ...faculty.map((p) {
            final pay = HierarchyAdapter.computePayrollPreview(p);
            final isSelected =
                isDesktop && selectedProfile?.userId == p.userId;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: GestureDetector(
                onTap: () {
                  if (isDesktop) {
                    setState(() => _selectedPayrollUserId = p.userId);
                  } else {
                    _showPaySlipModal(pay, currency, isDark);
                  }
                },
                child: Container(
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    color: TierPalette.surfaceCard(isDark),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: isSelected
                          ? TierPalette.staffIndigo
                          : TierPalette.hairlineBorder(isDark),
                      width: isSelected ? 1.8 : 1.0,
                    ),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: TierPalette.softTint(
                            TierPalette.staffIndigo, isDark),
                        child: Text(
                          p.fullName.isNotEmpty ? p.fullName[0] : 'F',
                          style: const TextStyle(
                            color: TierPalette.staffIndigo,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.fullName,
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: TierPalette.textPrimary(isDark),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '${pay.payBasisLabel} · Deductions: $currency ${pay.taxDeduction.toStringAsFixed(0)}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: TierPalette.textSecondary(isDark),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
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
                          Text(
                            isDesktop ? 'Selected slip' : 'Tap for slip',
                            style: TextStyle(
                              fontSize: 10.5,
                              color: isSelected
                                  ? TierPalette.staffIndigo
                                  : AppConstants.primaryIndigo,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        const SizedBox(height: 14),
        Text(
          'Reimbursements & Expense Claims',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 15,
            color: TierPalette.textPrimary(isDark),
          ),
        ),
        const SizedBox(height: 8),
        if (claims.isEmpty)
          const EduFlowCard(
            child: Text('No expense claims submitted yet.'),
          )
        else
          ...claims.map((c) {
            final status = (c['status'] ?? 'submitted').toString();
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: EduFlowCard(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '${c['staff_name']} · ${c['category']}',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: TierPalette.textPrimary(isDark),
                            ),
                          ),
                        ),
                        Text(
                          '$currency ${c['amount']}',
                          style: TierPalette.tabular(
                            TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 13.5,
                              color: TierPalette.textPrimary(isDark),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${(c['note'] ?? '').toString().isEmpty ? 'Reimbursement request' : c['note']}',
                            style: TextStyle(
                              fontSize: 12,
                              color: TierPalette.textSecondary(isDark),
                            ),
                          ),
                        ),
                        status == 'approved'
                            ? EduFlowStatusBadge.active(
                                label: 'APPROVED', showArrow: false)
                            : EduFlowStatusBadge.pending(
                                label: status.toUpperCase(), showArrow: false),
                      ],
                    ),
                    if (status == 'submitted' &&
                        auth.hasPermission('teachers.manage')) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          TextButton.icon(
                            onPressed: () async {
                              if (hierarchy != null) {
                                await hierarchy.updateReimbursementStatus(
                                    c['id'] as int, 'approved');
                              } else {
                                setState(() => c['status'] = 'approved');
                              }
                            },
                            icon: const Icon(Icons.check_rounded, size: 15),
                            label: const Text('Approve'),
                          ),
                          TextButton.icon(
                            onPressed: () async {
                              if (hierarchy != null) {
                                await hierarchy.updateReimbursementStatus(
                                    c['id'] as int, 'rejected');
                              } else {
                                setState(() => c['status'] = 'rejected');
                              }
                            },
                            icon: const Icon(Icons.close_rounded, size: 15),
                            label: const Text('Reject'),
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

    if (!isDesktop || selectedProfile == null) {
      return rosterSection;
    }

    final selectedPay = HierarchyAdapter.computePayrollPreview(selectedProfile);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(flex: 6, child: rosterSection),
        const SizedBox(width: 16),
        Expanded(
          flex: 5,
          child: EduFlowCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: TierPalette.softTint(
                            const Color(0xFF10B981), isDark),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.payments_rounded,
                          color: Color(0xFF10B981), size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Itemized Monthly Pay Slip',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15.5,
                              color: TierPalette.textPrimary(isDark),
                            ),
                          ),
                          Text(
                            '${selectedPay.profile.fullName} · ${selectedPay.profile.employeeCode}',
                            style: TextStyle(
                              fontSize: 12,
                              color: TierPalette.textSecondary(isDark),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _buildPaySlipBreakdown(selectedPay, currency, isDark),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPaySlipBreakdown(
      PayrollPreview pay, String currency, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _slipRow('Pay Basis', pay.payBasisLabel, isDark),
        Divider(color: TierPalette.hairlineBorder(isDark)),
        _slipRow('Basic Salary (50%)',
            '$currency ${pay.basicPay.toStringAsFixed(0)}', isDark),
        _slipRow('HRA (25%)', '$currency ${pay.hra.toStringAsFixed(0)}', isDark),
        _slipRow('Academic Allowance (25%)',
            '$currency ${pay.allowances.toStringAsFixed(0)}', isDark),
        _slipRow('Gross Monthly Earnings',
            '$currency ${pay.grossMonthly.toStringAsFixed(0)}', isDark,
            bold: true),
        Divider(color: TierPalette.hairlineBorder(isDark)),
        _slipRow('TDS (Income Tax)',
            '- $currency ${pay.tdsDeduction.toStringAsFixed(0)}', isDark),
        _slipRow('Provident Fund (PF)',
            '- $currency ${pay.pfDeduction.toStringAsFixed(0)}', isDark),
        _slipRow('Professional Tax',
            '- $currency ${pay.professionalTax.toStringAsFixed(0)}', isDark),
        _slipRow('Total Tax & Deductions',
            '- $currency ${pay.taxDeduction.toStringAsFixed(0)}', isDark),
        Divider(color: TierPalette.hairlineBorder(isDark)),
        _slipRow('Net Payable', '$currency ${pay.netPay.toStringAsFixed(0)}',
            isDark,
            bold: true, accentColor: const Color(0xFF10B981)),
      ],
    );
  }

  void _showPaySlipModal(PayrollPreview pay, String currency, bool isDark) {
    showEduFlowModal<void>(
      context: context,
      builder: (ctx) => EduFlowFormSheet(
        title: 'Monthly Pay Slip',
        subtitle: '${pay.profile.fullName} · ${pay.profile.employeeCode}',
        icon: Icons.payments_rounded,
        body: _buildPaySlipBreakdown(pay, currency, isDark),
        actions: [
          FilledButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  Widget _slipRow(String k, String v, bool isDark,
      {bool bold = false, Color? accentColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              k,
              style: TextStyle(
                fontSize: 13,
                fontWeight: bold ? FontWeight.bold : FontWeight.w500,
                color: bold
                    ? TierPalette.textPrimary(isDark)
                    : TierPalette.textSecondary(isDark),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            v,
            style: TierPalette.tabular(
              TextStyle(
                fontSize: bold ? 14.5 : 13,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                color: accentColor ?? TierPalette.textPrimary(isDark),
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
                decoration:
                    const InputDecoration(labelText: 'Expense Category')),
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
                    'status': 'submitted',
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

  // ---- Module 3: Lesson Planning, Resource Repository & Syllabus Tracking ----
  Widget _buildLessonPlansModule(
    AuthProvider auth,
    HierarchyProvider? hierarchy,
    bool isDark,
  ) {
    final progressMap = hierarchy?.syllabusProgress ?? _localSyllabus;
    final objectivesMap = hierarchy?.lessonObjectives ?? _localObjectives;
    final resourcesMap = hierarchy?.subjectResources ?? _localResources;
    final canManageSubjects = auth.hasPermission('subjects.manage');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Lesson Plans, Resource Repository & Syllabus Tracking',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 15.5,
            color: TierPalette.textPrimary(isDark),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Track unit objectives, attach teaching resources, view linked LMS coursework & update syllabus coverage.',
          style: TextStyle(
            fontSize: 12,
            color: TierPalette.textSecondary(isDark),
          ),
        ),
        const SizedBox(height: 10),
        if (_subjects.isEmpty)
          const EduFlowCard(
            child:
                Text('No subjects found. Create subjects in Classes & Subjects.'),
          )
        else
          ..._subjects.map((raw) {
            final sub = Map<String, dynamic>.from(raw as Map);
            final key = '${sub['id']}';
            final pct = progressMap[key] ?? 0.35;
            final objective = objectivesMap[key];
            final resources = resourcesMap[key] ?? const <String>[];
            final linkedAssignments = _assignments
                .whereType<Map>()
                .where((a) =>
                    HierarchyAdapter.asInt(a['subject_id']) ==
                    HierarchyAdapter.asInt(sub['id']))
                .length;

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
                              Text(
                                '${sub['name']}',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14.5,
                                  color: TierPalette.textPrimary(isDark),
                                ),
                              ),
                              Text(
                                '${sub['class_name'] ?? 'General'} · Faculty: ${sub['teacher_name'] ?? 'Unassigned'} · $linkedAssignments LMS task(s)',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: TierPalette.textSecondary(isDark),
                                ),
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
                    if ((sub['syllabus_description'] ?? '')
                        .toString()
                        .isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'Syllabus: ${sub['syllabus_description']}',
                          style: TextStyle(
                            fontSize: 12,
                            color: TierPalette.textSecondary(isDark),
                          ),
                        ),
                      ),
                    if (objective != null && objective.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'Current Objective: $objective',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: TierPalette.textPrimary(isDark),
                          ),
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
                    if (resources.isNotEmpty) ...[
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: resources
                            .map((r) => Chip(
                                  avatar: const Icon(Icons.link_rounded,
                                      size: 14),
                                  label: Text(r,
                                      style: const TextStyle(fontSize: 11)),
                                ))
                            .toList(),
                      ),
                      const SizedBox(height: 8),
                    ],
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => _openObjectiveSheet(
                              sub, objective, hierarchy, canManageSubjects),
                          icon: const Icon(Icons.edit_note_rounded, size: 16),
                          label: const Text('Lesson Plan & Objective'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _openResourceSheet(key, hierarchy),
                          icon: const Icon(Icons.attach_file_rounded, size: 16),
                          label: const Text('Add Resource'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Future<void> _openObjectiveSheet(
    Map<String, dynamic> sub,
    String? existingObjective,
    HierarchyProvider? hierarchy,
    bool canManageSubjects,
  ) async {
    final key = '${sub['id']}';
    final objCtrl = TextEditingController(text: existingObjective ?? '');
    final syllabusCtrl = TextEditingController(
      text: (sub['syllabus_description'] ?? '').toString(),
    );
    bool syncServer = canManageSubjects;
    bool saving = false;

    await showEduFlowModal<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => EduFlowFormSheet(
          title: 'Lesson Plan · ${sub['name']}',
          icon: Icons.menu_book_rounded,
          body: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: objCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Weekly Learning Objective',
                  hintText: 'e.g. Derive quadratic roots & graph parabolas',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: syllabusCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Syllabus Description / Units',
                ),
              ),
              if (canManageSubjects)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Save syllabus description to server',
                      style: TextStyle(fontSize: 13)),
                  value: syncServer,
                  onChanged: (v) => setModal(() => syncServer = v),
                ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      setModal(() => saving = true);
                      final obj = objCtrl.text.trim();
                      if (hierarchy != null) {
                        await hierarchy.setLessonObjective(key, obj);
                      } else {
                        setState(() => _localObjectives[key] = obj);
                      }
                      if (syncServer && canManageSubjects) {
                        try {
                          await ApiService().put('/subjects/${sub['id']}', {
                            'syllabus_description': syllabusCtrl.text.trim(),
                          });
                        } catch (e) {
                          if (mounted) {
                            EduFlowToast.showWarning(ctx, friendlyError(e));
                          }
                        }
                      }
                      if (!mounted) return;
                      Navigator.pop(ctx);
                      EduFlowToast.showSuccess(
                          context, 'Lesson plan & objective updated.');
                      _loadData();
                    },
              child: Text(saving ? 'Saving...' : 'Save Plan'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openResourceSheet(
      String subjectKey, HierarchyProvider? hierarchy) async {
    final resCtrl = TextEditingController();
    await showEduFlowModal<void>(
      context: context,
      builder: (ctx) => EduFlowFormSheet(
        title: 'Add Teaching Resource',
        icon: Icons.library_add_rounded,
        body: TextField(
          controller: resCtrl,
          decoration: const InputDecoration(
            labelText: 'Resource Title or URL',
            hintText: 'e.g. Lab Worksheet PDF / Video Lecture Link',
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final text = resCtrl.text.trim();
              if (text.isEmpty) return;
              if (hierarchy != null) {
                await hierarchy.addSubjectResource(subjectKey, text);
              } else {
                setState(() {
                  final list =
                      List<String>.from(_localResources[subjectKey] ?? const []);
                  list.insert(0, text);
                  _localResources[subjectKey] = list;
                });
              }
              if (mounted) {
                Navigator.pop(ctx);
                EduFlowToast.showSuccess(
                    context, 'Added to subject repository.');
              }
            },
            child: const Text('Attach Resource'),
          ),
        ],
      ),
    );
  }

  // ---- Module 4: Automated Absent-Teacher Substitution Engine ----
  Widget _buildSubstitutionModule(
    AuthProvider auth,
    HierarchyProvider? hierarchy,
    List<FacultyCrossWingProfile> faculty,
    bool isDark,
    bool isDesktop,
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

    final absentProfile =
        faculty.where((f) => f.userId == _absentTeacherUserId);
    final absentName =
        absentProfile.isNotEmpty ? absentProfile.first.fullName : 'Lecturer';

    final candidates = selectedSlot != null && _absentTeacherUserId != null
        ? HierarchyAdapter.findSubstituteCandidates(
            allFaculty: faculty,
            allTimetableSlots: _timetableSlots,
            absentTeacherUserId: _absentTeacherUserId!,
            dayOfWeek: _subDay,
            startTime:
                HierarchyAdapter.asStr(selectedSlot['start_time'], '09:00'),
            endTime: HierarchyAdapter.asStr(selectedSlot['end_time'], '09:45'),
            subjectName: selectedSlot['subject_name']?.toString(),
            departmentName: absentProfile.isNotEmpty
                ? absentProfile.first.departmentName
                : null,
          )
        : <SubstituteCandidate>[];

    final controlsPane = EduFlowCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Automated Conflict-Free Substitute Matcher',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15,
              color: TierPalette.textPrimary(isDark),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Checks timetable availability across Primary, Secondary & Higher Ed wings before assigning cover.',
            style: TextStyle(
              fontSize: 12,
              color: TierPalette.textSecondary(isDark),
            ),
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
                        value: HierarchyAdapter.asInt(t['user_id'] ?? t['id']),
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
              style: TextStyle(
                fontSize: 12.5,
                color: TierPalette.textSecondary(isDark),
              ),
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
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _notificationChannel,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Notification Engine'),
            items: const [
              DropdownMenuItem(
                value: 'chat_and_notice',
                child: Text('Faculty Chat + Notice Broadcast'),
              ),
              DropdownMenuItem(
                value: 'chat',
                child: Text('Faculty Chat (#teachers) Only'),
              ),
            ],
            onChanged: (v) => setState(
                () => _notificationChannel = v ?? 'chat_and_notice'),
          ),
        ],
      ),
    );

    final resultsPane = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (candidates.isNotEmpty && selectedSlot != null) ...[
          Text(
            'Ranked Available Substitutes',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15,
              color: TierPalette.textPrimary(isDark),
            ),
          ),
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
                                  child: Text(
                                    c.profile.fullName,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: TierPalette.textPrimary(isDark),
                                    ),
                                  ),
                                ),
                                c.isFree
                                    ? EduFlowStatusBadge.active(
                                        label: 'FREE', showArrow: false)
                                    : EduFlowStatusBadge.pending(
                                        label: 'CONFLICT', showArrow: false),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              c.matchReason,
                              style: TextStyle(
                                fontSize: 12,
                                color: TierPalette.textSecondary(isDark),
                              ),
                            ),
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
                                final classLabel =
                                    '${selectedSlot['class_name'] ?? 'Class #${selectedSlot['class_id']}'}';
                                final channelLabel =
                                    _notificationChannel == 'chat_and_notice'
                                        ? 'Chat + Notice'
                                        : 'Faculty Chat';
                                final msg =
                                    'Cover Assigned: ${c.profile.fullName} will cover $subName ($classLabel, $window on ${_dayNames[_subDay]}) for $absentName.';

                                if (hierarchy != null) {
                                  await hierarchy.logSubstitution(
                                    absentTeacher: absentName,
                                    substituteTeacher: c.profile.fullName,
                                    className: classLabel,
                                    subjectName: subName,
                                    dayLabel: _dayNames[_subDay],
                                    timeWindow: window,
                                    notificationChannel: channelLabel,
                                  );
                                } else {
                                  setState(() {
                                    _localSubs.insert(0, {
                                      'absent_teacher': absentName,
                                      'substitute_teacher': c.profile.fullName,
                                      'class_name': classLabel,
                                      'subject_name': subName,
                                      'day': _dayNames[_subDay],
                                      'time': window,
                                      'channel': channelLabel,
                                    });
                                  });
                                }

                                try {
                                  await ApiService().post('/chat/messages', {
                                    'channel': 'teachers',
                                    'message': msg,
                                  });
                                } catch (_) {}

                                if (_notificationChannel == 'chat_and_notice' &&
                                    auth.hasPermission('notices.manage')) {
                                  try {
                                    await ApiService().post('/notices', {
                                      'title': 'Faculty Cover Alert: $subName',
                                      'content': msg,
                                      'target_audience': 'teachers',
                                      'priority': 'high',
                                    });
                                  } catch (_) {}
                                }

                                if (mounted) {
                                  EduFlowToast.showSuccess(
                                    context,
                                    'Assigned ${c.profile.fullName} & dispatched alert ($channelLabel).',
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
          Text(
            'Recent Substitution Log',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15,
              color: TierPalette.textPrimary(isDark),
            ),
          ),
          const SizedBox(height: 8),
          ...subLogs.take(5).map((log) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: EduFlowCard(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '${log['substitute_teacher']} covered ${log['subject_name']} (${log['day']} ${log['time']}) for ${log['absent_teacher']}',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: TierPalette.textPrimary(isDark),
                          ),
                        ),
                      ),
                      if (log['channel'] != null) ...[
                        const SizedBox(width: 8),
                        EduFlowStatusBadge.event(label: '${log['channel']}'),
                      ],
                    ],
                  ),
                ),
              )),
        ],
      ],
    );

    if (isDesktop) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 5, child: controlsPane),
          const SizedBox(width: 16),
          Expanded(flex: 6, child: resultsPane),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        controlsPane,
        if (candidates.isNotEmpty || subLogs.isNotEmpty) ...[
          const SizedBox(height: 14),
          resultsPane,
        ],
      ],
    );
  }

  // ---- Module 5: Tasks, Duties, Appraisals & Feedback Surveys ----
  Widget _buildDutiesAppraisalsModule(
    HierarchyProvider? hierarchy,
    List<FacultyCrossWingProfile> faculty,
    bool isDark,
    bool isDesktop,
  ) {
    final duties = hierarchy?.dutyAllocations ?? _localDuties;
    final appraisals = hierarchy?.appraisals ?? _localAppraisals;
    final surveys = hierarchy?.feedbackSurveys ?? _localSurveys;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Exam Invigilation & Event Duties (${_exams.length} Exam Cycles)',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15.5,
                  color: TierPalette.textPrimary(isDark),
                ),
              ),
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
            child: Text(
                'No duties assigned yet. Tap Assign Duty to allocate invigilators.'),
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
                            Text(
                              '${d['duty_title']}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: TierPalette.textPrimary(isDark),
                              ),
                            ),
                            Text(
                              '${d['faculty_name']} · ${d['schedule_label']}',
                              style: TextStyle(
                                fontSize: 12,
                                color: TierPalette.textSecondary(isDark),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              )),
        const SizedBox(height: 16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Performance Evaluations & Faculty Feedback',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 15.5,
                  color: TierPalette.textPrimary(isDark),
                ),
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _openAppraisalSheet(hierarchy, faculty),
                  icon: const Icon(Icons.rate_review_outlined, size: 16),
                  label: const Text('Evaluate'),
                ),
                OutlinedButton.icon(
                  onPressed: () => _openSurveySheet(hierarchy),
                  icon: const Icon(Icons.forum_outlined, size: 16),
                  label: const Text('Survey'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (appraisals.isNotEmpty) ...[
          ...appraisals.take(4).map((a) => Padding(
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
                            Text(
                              '${a['faculty_name']}',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 13.5,
                                color: TierPalette.textPrimary(isDark),
                              ),
                            ),
                            Text(
                              '${a['note']}',
                              style: TextStyle(
                                fontSize: 12,
                                color: TierPalette.textSecondary(isDark),
                              ),
                            ),
                          ],
                        ),
                      ),
                      EduFlowStatusBadge.active(
                        label: '${a['score']} / 5.0',
                        showArrow: false,
                      ),
                    ],
                  ),
                ),
              )),
          const SizedBox(height: 8),
        ],
        if (surveys.isNotEmpty) ...[
          ...surveys.take(3).map((s) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: EduFlowCard(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      const Icon(Icons.star_rounded,
                          color: TierPalette.facultyAmber, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${s['role']} (${s['rating']}/5): ${s['comment']}',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: TierPalette.textPrimary(isDark),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              )),
          const SizedBox(height: 8),
        ],
        Text(
          'Faculty Workload Index',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: TierPalette.textSecondary(isDark),
          ),
        ),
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
                          Text(
                            p.fullName,
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                              color: TierPalette.textPrimary(isDark),
                            ),
                          ),
                          Text(
                            '${p.wingsTaught.length} wing(s) · ${p.subjectNames.length} subject(s)',
                            style: TextStyle(
                              fontSize: 12,
                              color: TierPalette.textSecondary(isDark),
                            ),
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

  Future<void> _openAppraisalSheet(
    HierarchyProvider? hierarchy,
    List<FacultyCrossWingProfile> faculty,
  ) async {
    int? selectedUserId = faculty.isNotEmpty ? faculty.first.userId : null;
    String selectedName =
        faculty.isNotEmpty ? faculty.first.fullName : 'Senior Faculty';
    double pedagogy = 4.5;
    double punctuality = 4.5;
    double collaboration = 4.5;
    final noteCtrl = TextEditingController(
      text: 'Strong multi-wing instructional delivery & assessment discipline.',
    );

    await showEduFlowModal<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => EduFlowFormSheet(
          title: 'Performance Evaluation Rubric',
          icon: Icons.rate_review_rounded,
          body: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (faculty.isNotEmpty)
                DropdownButtonFormField<int>(
                  value: selectedUserId,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Faculty Member'),
                  items: faculty
                      .map((f) => DropdownMenuItem<int>(
                            value: f.userId,
                            child: Text(f.fullName),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    final match = faculty.firstWhere((f) => f.userId == v);
                    setModal(() {
                      selectedUserId = v;
                      selectedName = match.fullName;
                    });
                  },
                ),
              const SizedBox(height: 12),
              Text('Pedagogy & Lesson Clarity (${pedagogy.toStringAsFixed(1)}/5)'),
              Slider(
                min: 1,
                max: 5,
                divisions: 8,
                value: pedagogy,
                onChanged: (v) => setModal(() => pedagogy = v),
              ),
              Text('Punctuality & Timetable (${punctuality.toStringAsFixed(1)}/5)'),
              Slider(
                min: 1,
                max: 5,
                divisions: 8,
                value: punctuality,
                onChanged: (v) => setModal(() => punctuality = v),
              ),
              Text(
                  'Department Collaboration (${collaboration.toStringAsFixed(1)}/5)'),
              Slider(
                min: 1,
                max: 5,
                divisions: 8,
                value: collaboration,
                onChanged: (v) => setModal(() => collaboration = v),
              ),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(labelText: 'Evaluation Notes'),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (hierarchy != null) {
                  await hierarchy.addAppraisal(
                    facultyName: selectedName,
                    pedagogy: pedagogy,
                    punctuality: punctuality,
                    collaboration: collaboration,
                    note: noteCtrl.text.trim(),
                  );
                } else {
                  final avg = (pedagogy + punctuality + collaboration) / 3.0;
                  setState(() {
                    _localAppraisals.insert(0, {
                      'faculty_name': selectedName,
                      'score': double.parse(avg.toStringAsFixed(1)),
                      'note': noteCtrl.text.trim(),
                    });
                  });
                }
                if (mounted) {
                  Navigator.pop(ctx);
                  EduFlowToast.showSuccess(
                      context, 'Performance evaluation saved.');
                }
              },
              child: const Text('Save Evaluation'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openSurveySheet(HierarchyProvider? hierarchy) async {
    String role = 'Department Peer';
    int rating = 5;
    final commentCtrl = TextEditingController();

    await showEduFlowModal<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => EduFlowFormSheet(
          title: 'Campus Feedback Survey',
          icon: Icons.forum_rounded,
          body: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: role,
                isExpanded: true,
                decoration:
                    const InputDecoration(labelText: 'Respondent Perspective'),
                items: const [
                  DropdownMenuItem(
                      value: 'Department Peer', child: Text('Department Peer')),
                  DropdownMenuItem(
                      value: 'Wing Principal', child: Text('Wing Principal')),
                  DropdownMenuItem(
                      value: 'Student Cohort', child: Text('Student Cohort')),
                ],
                onChanged: (v) => setModal(() => role = v ?? role),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                value: rating,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Rating (1–5)'),
                items: [5, 4, 3, 2, 1]
                    .map((n) => DropdownMenuItem<int>(
                          value: n,
                          child: Text('$n / 5 Stars'),
                        ))
                    .toList(),
                onChanged: (v) => setModal(() => rating = v ?? 5),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: commentCtrl,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Feedback Summary'),
              ),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                final text = commentCtrl.text.trim().isEmpty
                    ? 'Positive institutional feedback'
                    : commentCtrl.text.trim();
                if (hierarchy != null) {
                  await hierarchy.submitFeedbackSurvey(
                    respondentRole: role,
                    rating: rating,
                    comment: text,
                  );
                } else {
                  setState(() {
                    _localSurveys.insert(0, {
                      'role': role,
                      'rating': rating,
                      'comment': text,
                    });
                  });
                }
                if (mounted) {
                  Navigator.pop(ctx);
                  EduFlowToast.showSuccess(
                      context, 'Feedback survey recorded.');
                }
              },
              child: const Text('Submit Survey'),
            ),
          ],
        ),
      ),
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
                  decoration:
                      const InputDecoration(labelText: 'Schedule & Room')),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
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

  Future<void> _openSalaryStructureSheet(int? defaultUserId,
      {Map<String, dynamic>? existing}) async {
    final roster = _staffDirectory.isNotEmpty
        ? _staffDirectory.whereType<Map>().toList()
        : _teachers
            .whereType<Map>()
            .map((t) => {
                  'id': t['user_id'] ?? t['id'],
                  'full_name': t['full_name'],
                  'staff_category': 'teaching',
                })
            .toList();
    int? selectedUserId = existing != null
        ? HierarchyAdapter.asInt(existing['user_id'])
        : (defaultUserId ??
            (roster.isNotEmpty ? HierarchyAdapter.asInt(roster.first['id']) : null));
    if (selectedUserId == null) {
      EduFlowToast.showError(context, 'Add teaching or support staff first.');
      return;
    }
    String category =
        (existing?['staff_category'] ?? 'teaching').toString();
    final desigCtrl = TextEditingController(
        text: (existing?['designation'] ?? 'Faculty / Staff').toString());
    final basicCtrl = TextEditingController(
        text: '${existing?['basic_salary'] ?? 25000}');
    final hraCtrl =
        TextEditingController(text: '${existing?['hra'] ?? 8000}');
    final allowCtrl = TextEditingController(text: '2000');
    final deductCtrl = TextEditingController(text: '1800');
    final bankCtrl =
        TextEditingController(text: '${existing?['bank_name'] ?? ''}');
    final last4Ctrl = TextEditingController(
        text: '${existing?['bank_account_last4'] ?? ''}');

    await showEduFlowModal<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => EduFlowFormSheet(
          title: 'Configure Staff Salary Structure',
          icon: Icons.account_balance_wallet_rounded,
          body: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (roster.isNotEmpty)
                DropdownButtonFormField<int>(
                  value: roster.any((r) =>
                          HierarchyAdapter.asInt(r['id']) == selectedUserId)
                      ? selectedUserId
                      : HierarchyAdapter.asInt(roster.first['id']),
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Staff Member'),
                  items: roster
                      .map((r) => DropdownMenuItem<int>(
                            value: HierarchyAdapter.asInt(r['id']),
                            child: Text(
                                '${r['full_name']} (${r['staff_category'] ?? 'staff'})'),
                          ))
                      .toList(),
                  onChanged: (v) => setModal(() => selectedUserId = v),
                ),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                value: category,
                decoration: const InputDecoration(labelText: 'Staff Category'),
                items: const [
                  DropdownMenuItem(value: 'teaching', child: Text('Teaching')),
                  DropdownMenuItem(value: 'support', child: Text('Support')),
                ],
                onChanged: (v) => setModal(() => category = v ?? 'teaching'),
              ),
              const SizedBox(height: 10),
              TextField(
                  controller: desigCtrl,
                  decoration: const InputDecoration(labelText: 'Designation')),
              const SizedBox(height: 10),
              TextField(
                controller: basicCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Basic Salary'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: hraCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'HRA'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: allowCtrl,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'Special Allowances'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: deductCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'PF / Tax Deductions'),
              ),
              const SizedBox(height: 10),
              TextField(
                  controller: bankCtrl,
                  decoration: const InputDecoration(labelText: 'Bank Name')),
              const SizedBox(height: 10),
              TextField(
                  controller: last4Ctrl,
                  decoration:
                      const InputDecoration(labelText: 'Account Last 4 Digits')),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                try {
                  await ApiService().put('/payroll/structures/$selectedUserId', {
                    'staff_category': category,
                    'designation': desigCtrl.text.trim(),
                    'basic_salary':
                        double.tryParse(basicCtrl.text.trim()) ?? 0.0,
                    'hra': double.tryParse(hraCtrl.text.trim()) ?? 0.0,
                    'allowances': {
                      'special': double.tryParse(allowCtrl.text.trim()) ?? 0.0
                    },
                    'deductions': {
                      'pf_tax': double.tryParse(deductCtrl.text.trim()) ?? 0.0
                    },
                    'bank_name': bankCtrl.text.trim().isEmpty
                        ? null
                        : bankCtrl.text.trim(),
                    'bank_account_last4': last4Ctrl.text.trim().isEmpty
                        ? null
                        : last4Ctrl.text.trim(),
                  });
                  if (mounted) {
                    Navigator.pop(ctx);
                    EduFlowToast.showSuccess(
                        context, 'Salary structure saved.');
                    await _loadData();
                  }
                } catch (e) {
                  if (mounted) {
                    EduFlowToast.showError(context, friendlyError(e));
                  }
                }
              },
              child: const Text('Save Salary'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openGeneratePayrollSheet() async {
    final monthCtrl = TextEditingController(text: _payrollMonth);
    final daysCtrl = TextEditingController(text: '26');
    await showEduFlowModal<void>(
      context: context,
      builder: (ctx) => EduFlowFormSheet(
        title: 'Generate Monthly Payroll',
        icon: Icons.calculate_rounded,
        body: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: monthCtrl,
              decoration: const InputDecoration(labelText: 'Month (YYYY-MM)'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: daysCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Working Days'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              try {
                final m = monthCtrl.text.trim();
                await ApiService().post('/payroll/generate', {
                  'month': m,
                  'working_days': int.tryParse(daysCtrl.text.trim()) ?? 26,
                });
                if (mounted) {
                  setState(() => _payrollMonth = m);
                  Navigator.pop(ctx);
                  EduFlowToast.showSuccess(
                      context, 'Payroll generated for $m.');
                  await _loadData();
                }
              } catch (e) {
                if (mounted) EduFlowToast.showError(context, friendlyError(e));
              }
            },
            child: const Text('Generate'),
          ),
        ],
      ),
    );
  }

  Future<void> _approvePayslip(int id) async {
    try {
      await ApiService().post('/payroll/payslips/$id/approve', {});
      await _loadData();
      if (mounted) EduFlowToast.showSuccess(context, 'Payslip approved.');
    } catch (e) {
      if (mounted) EduFlowToast.showError(context, friendlyError(e));
    }
  }

  Future<void> _payPayslipDialog(int id) async {
    final refCtrl = TextEditingController(
        text: 'UTR-${DateTime.now().millisecondsSinceEpoch}');
    await showEduFlowModal<void>(
      context: context,
      builder: (ctx) => EduFlowFormSheet(
        title: 'Disburse Salary Payment',
        icon: Icons.payments_rounded,
        body: TextField(
          controller: refCtrl,
          decoration:
              const InputDecoration(labelText: 'Bank / UTR Reference'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              try {
                await ApiService().post('/payroll/payslips/$id/pay', {
                  'payment_reference': refCtrl.text.trim(),
                  'notify_staff': true,
                });
                if (mounted) {
                  Navigator.pop(ctx);
                  EduFlowToast.showSuccess(
                      context, 'Salary disbursed & staff notified.');
                  await _loadData();
                }
              } catch (e) {
                if (mounted) EduFlowToast.showError(context, friendlyError(e));
              }
            },
            child: const Text('Confirm Paid'),
          ),
        ],
      ),
    );
  }

  String _formatIsoTime(String iso) {
    if (!iso.contains('T')) return _hhmmNow();
    final part = iso.split('T').last;
    return part.length >= 5 ? part.substring(0, 5) : _hhmmNow();
  }

  String _hhmmNow() {
    final now = DateTime.now();
    return '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
  }
}
