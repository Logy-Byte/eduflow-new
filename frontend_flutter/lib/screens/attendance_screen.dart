import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../state/auth_provider.dart';
import '../core/constants.dart';
import '../core/friendly_error.dart';
import '../widgets/api_error_notice.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/eduflow_illustrations.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/eduflow_toast.dart';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  List<dynamic> _classes = [];
  int? _selectedClassId;
  DateTime _selectedDate = DateTime.now();
  bool _periodMode = false;
  int _selectedPeriod = 1;
  List<dynamic> _students = [];
  Map<int, String> _attendanceMap =
      {}; // student_id -> 'present', 'absent', 'late'
  bool _isLoading = true;
  bool _isSaving = false;
  bool _showMarkingSheet = false;
  bool _notifyAbsentParents = true;
  List<dynamic> _studentLeaves = [];
  String? _error;
  bool _requiresSignIn = false;
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _sheetKey = GlobalKey();

  bool get _canMark =>
      context.read<AuthProvider>().hasPermission('attendance.mark');
  bool get _canApplyStudentLeave =>
      context.read<AuthProvider>().hasPermission('leaves.apply');
  bool get _canApproveStudentLeave {
    final auth = context.read<AuthProvider>();
    return auth.hasPermission('leaves.approve_student') ||
        auth.hasPermission('leaves.manage');
  }

  @override
  void initState() {
    super.initState();
    _loadClasses();
    _loadAttendanceMode();
  }

  Future<void> _loadAttendanceMode() async {
    try {
      final res = await ApiService().get('/institution-settings');
      if (!mounted || res is! Map) return;
      setState(() => _periodMode = (res['attendance_mode'] ?? 'daily') == 'period');
    } catch (_) {
      // Stays on the daily behaviour when the setting cannot be read.
    }
  }

  Future<void> _loadClasses() async {
    setState(() {
      _isLoading = true;
      _error = null;
      _requiresSignIn = false;
    });
    try {
      final resC = await ApiService().get('/classes');
      final leaveRes = await ApiService()
          .get('/leaves/requests')
          .catchError((_) => const []);
      if (!mounted) return;
      final classes = resC is List ? resC : <dynamic>[];
      final leavesList = leaveRes is List
          ? leaveRes
              .where((l) => l is Map && l['applicant_type'] == 'student')
              .toList()
          : <dynamic>[];
      setState(() => _studentLeaves = leavesList);
      if (classes.isNotEmpty) {
        setState(() {
          _classes = classes;
          _selectedClassId = classes.first['id'];
        });
        if (!_canMark) {
          final own = await ApiService().get('/students');
          if (own is List && own.isNotEmpty) {
            final ownClass = own.first['class_id'];
            if (mounted && _classes.any((c) => c['id'] == ownClass)) {
              setState(() => _selectedClassId = ownClass);
            }
          }
        }
        if (mounted) await _loadAttendanceSheet();
      } else {
        setState(() {
          _classes = classes;
          _students = [];
          _attendanceMap = {};
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _requiresSignIn = e is ApiException && e.statusCode == 401;
        _isLoading = false;
      });
    }
  }

  Future<void> _loadAttendanceSheet() async {
    if (_selectedClassId == null) return;
    setState(() {
      _isLoading = true;
      _error = null;
      _requiresSignIn = false;
    });
    try {
      final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);
      final studRes = await ApiService()
          .get('/students', queryParams: {'class_id': _selectedClassId});
      final attRes = await ApiService().get('/attendance/class', queryParams: {
        'class_id': _selectedClassId,
        'att_date': dateStr,
        if (_periodMode) 'period': _selectedPeriod,
      });

      if (!mounted) return;
      final studs = studRes is List ? studRes : [];
      final records = attRes is List ? attRes : [];

      final map = <int, String>{};
      if (_canMark) {
        for (var s in studs) {
          map[s['id']] = 'present';
        }
      }
      for (var r in records) {
        map[r['student_id']] = r['status'] ?? 'present';
      }

      setState(() {
        _students = studs;
        _attendanceMap = map;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _requiresSignIn = e is ApiException && e.statusCode == 401;
        _isLoading = false;
      });
    }
  }

  Future<void> _saveAttendance() async {
    if (_selectedClassId == null) return;
    setState(() => _isSaving = true);
    try {
      final dateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);
      final items = _attendanceMap.entries.map((e) {
        return {
          'student_id': e.key,
          'status': e.value,
        };
      }).toList();

      await ApiService().post(
        '/attendance/batch',
        {
          'class_id': _selectedClassId,
          'date': dateStr,
          if (_periodMode) 'period': _selectedPeriod,
          'attendances': items,
        },
        {'notify_absent': _notifyAbsentParents},
      );

      setState(() {
        _isSaving = false;
        _showMarkingSheet = false;
      });
      if (mounted) {
        EduFlowToast.showSuccess(
          context,
          'Attendance recorded successfully!',
        );
      }
    } catch (e) {
      setState(() => _isSaving = false);
      if (mounted) {
        EduFlowToast.showError(context, friendlyError(e));
      }
    }
  }

  int get _presentCount =>
      _attendanceMap.values.where((v) => v == 'present').length;
  int get _absentCount =>
      _attendanceMap.values.where((v) => v == 'absent').length;
  int get _lateCount => _attendanceMap.values.where((v) => v == 'late').length;

  void _scrollToSheet() {
    final sheetContext = _sheetKey.currentContext;
    if (sheetContext == null) return;
    Scrollable.ensureVisible(
      sheetContext,
      duration: const Duration(milliseconds: 350),
      curve: Curves.easeInOut,
      alignment: 0.0,
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  double? get _attendanceRate {
    final total = _attendanceMap.length;
    if (total == 0) return null;
    return ((_presentCount + (_lateCount * 0.5)) / total * 100)
        .clamp(0.0, 100.0);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dateDisplay = DateFormat('EEE, MMM d, yyyy').format(_selectedDate);

    return Scaffold(
      backgroundColor:
          isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      body: SingleChildScrollView(
        controller: _scrollController,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_isLoading) ...[
              const LinearProgressIndicator(minHeight: 2),
              const SizedBox(height: 12),
            ],
            if (_error != null) ...[
              ApiErrorNotice(
                message: _error!,
                onRetry: _loadClasses,
                requiresSignIn: _requiresSignIn,
              ),
              const SizedBox(height: 12),
            ],
            if (_periodMode) ...[
              Row(
                children: [
                  const Text('Period',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                  const SizedBox(width: 10),
                  DropdownButton<int>(
                    value: _selectedPeriod,
                    underline: const SizedBox.shrink(),
                    items: [
                      for (var p = 1; p <= 8; p++)
                        DropdownMenuItem<int>(value: p, child: Text('Period $p')),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setState(() => _selectedPeriod = v);
                      _loadAttendanceSheet();
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            // Date Switcher Row (< Tue, Nov 18, 2025 > with calendar icon)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: isDark ? AppConstants.darkSurface : Colors.white,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: const Icon(Icons.chevron_left_rounded, size: 22),
                    onPressed: () {
                      setState(() => _selectedDate =
                          _selectedDate.subtract(const Duration(days: 1)));
                      _loadAttendanceSheet();
                    },
                  ),
                  InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: _selectedDate,
                        firstDate: DateTime(2024),
                        lastDate: DateTime(2030),
                      );
                      if (picked != null) {
                        setState(() => _selectedDate = picked);
                        _loadAttendanceSheet();
                      }
                    },
                    child: Row(
                      children: [
                        Text(
                          dateDisplay,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color:
                                isDark ? Colors.white : const Color(0xFF1E1B4B),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.calendar_month_outlined,
                            size: 18, color: Color(0xFF6B51FF)),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right_rounded, size: 22),
                    onPressed: () {
                      setState(() => _selectedDate =
                          _selectedDate.add(const Duration(days: 1)));
                      _loadAttendanceSheet();
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // 3 Stat Cards (Present, Absent, Late)
            Row(
              children: [
                Expanded(
                  child: _attendanceStatCard(
                    icon: Icons.check_circle_rounded,
                    iconColor: const Color(0xFF10B981),
                    iconBg: const Color(0xFFE8F8F0),
                    label: 'Present',
                    count: _attendanceMap.isEmpty ? '—' : '$_presentCount',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _attendanceStatCard(
                    icon: Icons.error_rounded,
                    iconColor: const Color(0xFFEF4444),
                    iconBg: const Color(0xFFFEE2E2),
                    label: 'Absent',
                    count: _attendanceMap.isEmpty ? '—' : '$_absentCount',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _attendanceStatCard(
                    icon: Icons.schedule_rounded,
                    iconColor: const Color(0xFFF59E0B),
                    iconBg: const Color(0xFFFEF3C7),
                    label: 'Late',
                    count: _attendanceMap.isEmpty ? '—' : '$_lateCount',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Attendance Rate Circular Gauge Card
            EduFlowCard(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  if (_attendanceRate case final percentage?)
                    CircularAttendanceGauge(percentage: percentage, size: 100)
                  else
                    const SizedBox(
                      width: 100,
                      height: 100,
                      child: Center(
                        child: Text(
                          '—',
                          style: TextStyle(
                              fontSize: 22, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              'Attendance Rate',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: isDark
                                    ? Colors.white
                                    : const Color(0xFF1E1B4B),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          _attendanceRate == null
                              ? 'No records for this date'
                              : 'For the selected date',
                          style: TextStyle(
                              fontSize: 12, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Class-Wise Attendance Section
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Class-Wise Attendance',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF1E1B4B),
                  ),
                ),
                GestureDetector(
                  onTap: () {
                    final opening = !_showMarkingSheet;
                    setState(() => _showMarkingSheet = opening);
                    if (opening) {
                      WidgetsBinding.instance
                          .addPostFrameCallback((_) => _scrollToSheet());
                    }
                  },
                  child: Text(
                    _showMarkingSheet ? 'Close Sheet ✕' : 'View All  ›',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF5038ED),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Class Attendance Progress Items
            if (_classes.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Center(
                  child: Text(
                    'No classes available.',
                    style: TextStyle(color: Colors.grey.shade500),
                  ),
                ),
              )
            else
              ..._classes.map((c) {
                final isSelected = c['id'] == _selectedClassId;
                final name = '${c['name']} - ${c['section']}';
                return _classProgressItem(
                  name: name,
                  percent: null,
                  isSelected: isSelected,
                  onTap: () async {
                    setState(() {
                      _selectedClassId = c['id'];
                      _showMarkingSheet = true;
                    });
                    await _loadAttendanceSheet();
                    if (!mounted) return;
                    WidgetsBinding.instance
                        .addPostFrameCallback((_) => _scrollToSheet());
                  },
                );
              }),

            // Editable Attendance Sheet (if class selected or sheet requested)
            if (_showMarkingSheet && _students.isNotEmpty) ...[
              const SizedBox(height: 20),
              Row(
                key: _sheetKey,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Student Roll Sheet',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : const Color(0xFF1E1B4B),
                    ),
                  ),
                  if (_canMark)
                    EduFlowPillButton(
                      label: _isSaving ? 'Saving...' : 'Save Sheet',
                      icon: Icons.check,
                      height: 38,
                      onPressed: _isSaving ? null : _saveAttendance,
                    ),
                ],
              ),
              if (_canMark)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text(
                        'Notify absent parents (Call, SMS, WhatsApp & Email)',
                        style: TextStyle(
                            fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                      value: _notifyAbsentParents,
                      onChanged: (v) =>
                          setState(() => _notifyAbsentParents = v),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton.icon(
                        onPressed: _isSaving
                            ? null
                            : () async {
                                try {
                                  final d = _selectedDate
                                      .toIso8601String()
                                      .split('T')
                                      .first;
                                  final res = await ApiService().post(
                                    '/attendance/notify-absentees',
                                    {
                                      'att_date': d,
                                      if (_selectedClassId != null)
                                        'class_id': _selectedClassId,
                                      'channels': [
                                        'call',
                                        'sms',
                                        'whatsapp',
                                        'email'
                                      ],
                                    },
                                  );
                                  if (!mounted) return;
                                  final n = res is Map
                                      ? (res['notified_students'] ?? 0)
                                      : 0;
                                  EduFlowToast.showSuccess(
                                    context,
                                    'Absentee Call/SMS/WhatsApp/Email sent for $n student(s).',
                                  );
                                } catch (e) {
                                  if (mounted) {
                                    EduFlowToast.showError(
                                        context, friendlyError(e));
                                  }
                                }
                              },
                        icon: const Icon(Icons.call_outlined, size: 16),
                        label: const Text('Call / Notify Absent Parents Now'),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 10),
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _students.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final s = _students[i];
                  final sid = s['id'] as int;
                  final status = _attendanceMap[sid] ?? 'unmarked';

                  return EduFlowCard(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 18,
                          backgroundColor: const Color(0xFFF0EDFF),
                          child: Text(
                            (s['full_name'] ?? 'S')[0],
                            style: const TextStyle(
                              color: Color(0xFF5038ED),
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
                                s['full_name'] ?? '',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                              Text(
                                'Roll: ${s['roll_number'] ?? 'N/A'}',
                                style: TextStyle(
                                    fontSize: 11, color: Colors.grey.shade500),
                              ),
                            ],
                          ),
                        ),
                        if (_canMark) ...[
                          _statusPill(sid, 'present', 'P',
                              const Color(0xFF10B981), status == 'present'),
                          const SizedBox(width: 6),
                          _statusPill(sid, 'absent', 'A',
                              const Color(0xFFEF4444), status == 'absent'),
                          const SizedBox(width: 6),
                          _statusPill(sid, 'late', 'L', const Color(0xFFF59E0B),
                              status == 'late'),
                        ] else
                          EduFlowStatusBadge(label: status.toUpperCase()),
                      ],
                    ),
                  );
                },
              ),
            ],
            const SizedBox(height: 22),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Student Leave Approval Workflow',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF1E1B4B),
                  ),
                ),
                if (_canApplyStudentLeave)
                  TextButton.icon(
                    onPressed: _openApplyStudentLeaveModal,
                    icon: const Icon(Icons.event_note_rounded, size: 17),
                    label: const Text('Apply Leave'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (_studentLeaves.isEmpty)
              const EduFlowCard(
                padding: EdgeInsets.all(14),
                child: Text('No student leave requests yet.'),
              )
            else
              ..._studentLeaves.map((lv) {
                final status = (lv['status'] ?? 'pending').toString();
                final canAct = (status == 'pending' || status == 'in_review') &&
                    _canApproveStudentLeave;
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
                                '${lv['applicant_name'] ?? 'Student'} · ${lv['leave_type']}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.bold, fontSize: 13.5),
                              ),
                            ),
                            EduFlowStatusBadge(label: status.toUpperCase()),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${lv['start_date']} to ${lv['end_date']} (${lv['total_days']}d · Step ${lv['current_step']}/${lv['required_steps']}) — ${lv['reason']}',
                          style: TextStyle(
                              fontSize: 12, color: Colors.grey.shade600),
                        ),
                        if (canAct) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            children: [
                              if ((lv['required_steps'] ?? 1) == 2 &&
                                  (lv['current_step'] ?? 1) == 1)
                                TextButton.icon(
                                  onPressed: () =>
                                      _actStudentLeave(lv['id'] as int, 'forward'),
                                  icon: const Icon(Icons.forward_rounded,
                                      size: 16),
                                  label: const Text('Forward'),
                                ),
                              TextButton.icon(
                                onPressed: () =>
                                    _actStudentLeave(lv['id'] as int, 'approve'),
                                icon:
                                    const Icon(Icons.check_rounded, size: 16),
                                label: const Text('Approve'),
                              ),
                              TextButton.icon(
                                onPressed: () =>
                                    _actStudentLeave(lv['id'] as int, 'reject'),
                                icon:
                                    const Icon(Icons.close_rounded, size: 16),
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
        ),
      ),
    );
  }

  Future<void> _actStudentLeave(int leaveId, String action) async {
    try {
      await ApiService().post('/leaves/requests/$leaveId/action', {
        'action': action,
        'remarks': 'Updated via Student Attendance & Leaves',
      });
      if (mounted) {
        EduFlowToast.showSuccess(
            context, 'Student leave $action processed.');
        await _loadClasses();
      }
    } catch (e) {
      if (mounted) EduFlowToast.showError(context, friendlyError(e));
    }
  }

  Future<void> _openApplyStudentLeaveModal() async {
    final today = DateTime.now().toIso8601String().split('T').first;
    final startCtrl = TextEditingController(text: today);
    final endCtrl = TextEditingController(text: today);
    final reasonCtrl = TextEditingController();
    String leaveType = 'ML';
    await showEduFlowModal<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => EduFlowFormSheet(
          title: 'Apply Student Leave',
          icon: Icons.event_available_rounded,
          body: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: leaveType,
                decoration: const InputDecoration(labelText: 'Leave Category'),
                items: const [
                  DropdownMenuItem(value: 'ML', child: Text('Medical Leave (ML)')),
                  DropdownMenuItem(value: 'CL', child: Text('Casual Leave (CL)')),
                  DropdownMenuItem(value: 'EV', child: Text('Event / Sports (EV)')),
                ],
                onChanged: (v) => setModal(() => leaveType = v ?? 'ML'),
              ),
              const SizedBox(height: 10),
              TextField(
                  controller: startCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Start Date (YYYY-MM-DD)')),
              const SizedBox(height: 10),
              TextField(
                  controller: endCtrl,
                  decoration:
                      const InputDecoration(labelText: 'End Date (YYYY-MM-DD)')),
              const SizedBox(height: 10),
              TextField(
                  controller: reasonCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Reason')),
            ],
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                try {
                  await ApiService().post('/leaves/requests', {
                    'leave_type': leaveType,
                    'start_date': startCtrl.text.trim(),
                    'end_date': endCtrl.text.trim(),
                    'reason': reasonCtrl.text.trim().isEmpty
                        ? 'Student leave request'
                        : reasonCtrl.text.trim(),
                  });
                  if (mounted) {
                    Navigator.pop(ctx);
                    EduFlowToast.showSuccess(
                        context, 'Student leave submitted for approval.');
                    await _loadClasses();
                  }
                } catch (e) {
                  if (mounted) {
                    EduFlowToast.showError(context, friendlyError(e));
                  }
                }
              },
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _attendanceStatCard({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String label,
    required String count,
  }) {
    return EduFlowCard(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      child: Column(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: iconBg,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: Colors.grey.shade500,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            count,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: Color(0xFF0F172A),
            ),
          ),
        ],
      ),
    );
  }

  Widget _classProgressItem({
    required String name,
    required int? percent,
    bool isSelected = false,
    VoidCallback? onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: EduFlowCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: onTap,
        color: isSelected ? const Color(0xFFF5F3FF) : null,
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: const Color(0xFFF0EDFF),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.school_outlined,
                  color: Color(0xFF5038ED), size: 20),
            ),
            const SizedBox(width: 14),
            SizedBox(
              width: 80,
              child: Text(
                name,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 13,
                  color: Color(0xFF1E1B4B),
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Container(
                  height: 6,
                  color: const Color(0xFFEEF2F6),
                  alignment: Alignment.centerLeft,
                  child: percent == null
                      ? null
                      : FractionallySizedBox(
                          widthFactor: percent / 100.0,
                          child: const ColoredBox(color: Color(0xFF10B981)),
                        ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              percent == null ? '—' : '$percent%',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12,
                color: Color(0xFF1E1B4B),
              ),
            ),
            const SizedBox(width: 2),
            const Icon(Icons.chevron_right_rounded,
                size: 16, color: Color(0xFF94A3B8)),
          ],
        ),
      ),
    );
  }

  Widget _statusPill(
      int sid, String status, String label, Color color, bool isSelected) {
    return GestureDetector(
      onTap: () {
        setState(() {
          _attendanceMap[sid] = status;
        });
      },
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: isSelected ? color : color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: isSelected ? Colors.white : color,
          ),
        ),
      ),
    );
  }
}
