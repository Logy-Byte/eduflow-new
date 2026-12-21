import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';
import '../state/auth_provider.dart';
import '../widgets/api_error_notice.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/student_edit_form.dart';
import '../widgets/student_documents_card.dart';
import '../widgets/student_registration_wizard.dart';
import '../widgets/tier_architecture_widgets.dart';

class StudentDetailScreen extends StatefulWidget {
  final int studentId;
  final String title;
  final bool canManage;
  final List<dynamic> classes;

  const StudentDetailScreen({
    super.key,
    required this.studentId,
    required this.title,
    this.canManage = false,
    this.classes = const [],
  });

  @override
  State<StudentDetailScreen> createState() => _StudentDetailScreenState();
}

class _StudentDetailScreenState extends State<StudentDetailScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  Map<String, dynamic>? _data;
  List<dynamic> _classes = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 5, vsync: this);
    _classes = widget.classes;
    _load();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res =
          await ApiService().get('/students/${widget.studentId}/overview');
      if (_classes.isEmpty) {
        try {
          final clsRes = await ApiService().get('/classes');
          if (clsRes is List) _classes = clsRes;
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _data = res is Map ? Map<String, dynamic>.from(res) : {};
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _loading = false;
      });
    }
  }

  Future<void> _editStudent() async {
    final s = (_data?['student'] as Map?)?.cast<String, dynamic>();
    if (s == null) return;
    final body =
        await showStudentEditForm(context, student: s, classes: _classes);
    if (body == null) return;
    try {
      await ApiService().put('/students/${s['id']}', body);
      if (!mounted) return;
      EduFlowToast.showSuccess(context, 'Student updated.');
      _load();
    } catch (e) {
      if (mounted) EduFlowToast.showError(context, friendlyError(e));
    }
  }

  Future<void> _enrollStudent() async {
    final s = (_data?['student'] as Map?)?.cast<String, dynamic>();
    if (s == null) return;
    final ok = await showStudentRegistrationWizard(
      context,
      classes: _classes,
      existingStudent: s,
    );
    if (ok && mounted) _load();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final s = (_data?['student'] as Map?)?.cast<String, dynamic>() ?? {};
    final name = (s['full_name'] ?? widget.title).toString();

    return Scaffold(
      appBar: AppBar(
        title: Text(name),
        actions: [
          if (widget.canManage && s.isNotEmpty && s['class_id'] == null)
            TextButton.icon(
              onPressed: _enrollStudent,
              icon: const Icon(Icons.school_outlined, size: 18),
              label: const Text('Enroll'),
            ),
          if (widget.canManage && s.isNotEmpty)
            IconButton(
              onPressed: _editStudent,
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Edit Student',
            ),
          IconButton(
            onPressed: _load,
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabs: const [
            Tab(text: 'Profile & Parent'),
            Tab(text: 'Exams & Missed'),
            Tab(text: 'Attendance'),
            Tab(text: 'Fees & Docs'),
            Tab(text: 'Activity'),
          ],
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Padding(
                  padding: const EdgeInsets.all(18),
                  child: ApiErrorNotice(message: _error!, onRetry: _load),
                )
              : TabBarView(
                  controller: _tabs,
                  children: [
                    _buildProfileTab(isDark),
                    _buildExamsTab(isDark),
                    _buildAttendanceTab(isDark),
                    _buildFeesDocsTab(isDark),
                    _buildActivityTab(isDark),
                  ],
                ),
    );
  }

  Widget _buildProfileTab(bool isDark) {
    final auth = context.read<AuthProvider>();
    final s = (_data?['student'] as Map?)?.cast<String, dynamic>() ?? {};
    final att = (_data?['attendance'] as Map?)?.cast<String, dynamic>() ?? {};
    final fees = (_data?['fees'] as Map?)?.cast<String, dynamic>() ?? {};
    final taken = (_data?['exams_taken'] as List?) ?? [];
    final missed = (_data?['exams_missed'] as List?) ?? [];

    final admNo = HierarchyAdapter.asStr(
      s['admission_number'] ?? s['roll_number'],
      'ADM-${s['id'] ?? ''}',
    );
    final serial = HierarchyAdapter.generateCredentialSerial(
      orgSlug: auth.org?.slug ?? 'EDU',
      admissionOrRoll: admNo,
      kind: 'IDC',
    );
    final classLabel =
        '${s['class_name'] ?? 'Not Enrolled Yet'}${s['shift_name'] != null ? ' · ${s['shift_name']}' : ''}';

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DigitalIdAndCertificateCard(
            mode: 'id_card',
            institutionName: auth.org?.name ?? 'EduFlow Institution',
            studentName: (s['full_name'] ?? 'Student').toString(),
            classLabel: classLabel,
            admissionNumber: admNo,
            serialNumber: serial,
            bloodGroup: s['blood_group']?.toString(),
            emergencyContact: s['phone']?.toString(),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _statChip('Attendance', '${att['rate_percent'] ?? 0}%', isDark),
              _statChip('Exams Taken', '${taken.length}', isDark),
              _statChip('Exams Missed', '${missed.length}', isDark),
              _statChip('Fee Due', '₹${fees['balance_due'] ?? 0}', isDark),
            ],
          ),
          const SizedBox(height: 14),
          EduFlowCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Student Details',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                const SizedBox(height: 8),
                _kv('Studying Class',
                    '${s['class_name'] ?? 'Not Enrolled'}', isDark),
                _kv('Shift', '${s['shift_name'] ?? '—'}', isDark),
                _kv('Roll Number', '${s['roll_number'] ?? '—'}', isDark),
                _kv('Admission No.', '${s['admission_number'] ?? '—'}', isDark),
                _kv('Admission Date', '${s['admission_date'] ?? '—'}', isDark),
                _kv('Email', '${s['email'] ?? '—'}', isDark),
                _kv('Phone', '${s['phone'] ?? '—'}', isDark),
                _kv('DOB / Gender',
                    '${s['dob'] ?? '—'} · ${s['gender'] ?? '—'}', isDark),
                _kv('Blood Group', '${s['blood_group'] ?? '—'}', isDark),
                _kv('Address', '${s['address'] ?? '—'}', isDark),
                _kv('Status', '${s['status'] ?? 'active'}'.toUpperCase(),
                    isDark),
              ],
            ),
          ),
          const SizedBox(height: 12),
          EduFlowCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Parent / Guardian Contact',
                    style:
                        TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                const SizedBox(height: 8),
                _kv('Parent Name', '${s['parent_name'] ?? '—'}', isDark),
                _kv('Parent Phone', '${s['parent_phone'] ?? '—'}', isDark),
                _kv('Parent Email', '${s['parent_email'] ?? '—'}', isDark),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExamsTab(bool isDark) {
    final taken = (_data?['exams_taken'] as List?) ?? [];
    final missed = (_data?['exams_missed'] as List?) ?? [];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text('Exams Missed',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        const SizedBox(height: 8),
        if (missed.isEmpty)
          const EduFlowCard(child: Text('No missed exams found.'))
        else
          ...missed.map((item) {
            final m = item as Map;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: EduFlowCard(
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        color: Color(0xFFEF4444)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${m['exam_name']} · ${m['subject_name']}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          Text(
                            'Date: ${m['exam_date']} · ${m['start_time']}-${m['end_time']}',
                            style: TextStyle(
                                fontSize: 12,
                                color: TierPalette.textSecondary(isDark)),
                          ),
                        ],
                      ),
                    ),
                    const EduFlowStatusBadge(label: 'MISSED'),
                  ],
                ),
              ),
            );
          }),
        const SizedBox(height: 16),
        const Text('Exams & Marks History',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        const SizedBox(height: 8),
        if (taken.isEmpty)
          const EduFlowCard(child: Text('No exam marks recorded yet.'))
        else
          ...taken.map((item) {
            final g = item as Map;
            final marks = HierarchyAdapter.asDouble(g['marks_obtained']);
            final pass = HierarchyAdapter.asDouble(g['passing_marks'], 35.0);
            final passed = marks >= pass;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: EduFlowCard(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${g['exam_name']} · ${g['subject_name']}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          Text(
                            'Date: ${g['exam_date'] ?? '—'} · Grade: ${g['grade_letter'] ?? '—'}',
                            style: TextStyle(
                                fontSize: 12,
                                color: TierPalette.textSecondary(isDark)),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${g['marks_obtained']} / ${g['max_marks']}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 14),
                        ),
                        Text(
                          passed ? 'PASS' : 'FAIL',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: passed
                                ? const Color(0xFF10B981)
                                : const Color(0xFFEF4444),
                          ),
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

  Widget _buildAttendanceTab(bool isDark) {
    final att = (_data?['attendance'] as Map?)?.cast<String, dynamic>() ?? {};
    final history = (att['history'] as List?) ?? [];
    final rate = HierarchyAdapter.asDouble(att['rate_percent']);
    final rateColor = EduFlowColorHelper.attendanceRateColor(rate);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        EduFlowCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Attendance Summary',
                      style:
                          TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: rateColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      '${att['rate_percent'] ?? 0}%',
                      style: TextStyle(
                        color: rateColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _kv('Total Marked Days', '${att['total_days'] ?? 0}', isDark),
              _kv('Present', '${att['present'] ?? 0}', isDark),
              _kv('Absent', '${att['absent'] ?? 0}', isDark),
              _kv('Late', '${att['late'] ?? 0}', isDark),
              _kv('Excused', '${att['excused'] ?? 0}', isDark),
            ],
          ),
        ),
        const SizedBox(height: 12),
        const Text('Recent Attendance History',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
        const SizedBox(height: 8),
        if (history.isEmpty)
          const EduFlowCard(child: Text('No attendance records yet.'))
        else
          ...history.map((item) {
            final row = item as Map;
            final st = '${row['status'] ?? ''}';
            final stColor = EduFlowColorHelper.attendanceStatusColor(st);
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: EduFlowCard(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('${row['date'] ?? ''}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: stColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        st.toUpperCase(),
                        style: TextStyle(
                          color: stColor,
                          fontWeight: FontWeight.w700,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  Widget _buildFeesDocsTab(bool isDark) {
    final fees = (_data?['fees'] as Map?)?.cast<String, dynamic>() ?? {};
    final invoices = (fees['invoices'] as List?) ?? [];
    final leaves = (_data?['leaves'] as List?) ?? [];
    final certs = (_data?['certificates'] as List?) ?? [];
    final books = (_data?['library_issues'] as List?) ?? [];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        StudentDocumentsCard(studentId: widget.studentId),
        const SizedBox(height: 12),
        EduFlowCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Fee Summary',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              const SizedBox(height: 8),
              _kv('Total Invoiced', '₹${fees['total_invoiced'] ?? 0}', isDark),
              _kv('Total Paid', '₹${fees['total_paid'] ?? 0}', isDark),
              _kv('Balance Due', '₹${fees['balance_due'] ?? 0}', isDark),
            ],
          ),
        ),
        if (invoices.isNotEmpty) ...[
          const SizedBox(height: 12),
          const Text('Invoices',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
          const SizedBox(height: 6),
          ...invoices.map((item) {
            final inv = item as Map;
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: EduFlowCard(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${inv['title']} (${inv['invoice_number']})',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          Text('Due: ${inv['due_date']}',
                              style: TextStyle(
                                  fontSize: 12,
                                  color: TierPalette.textSecondary(isDark))),
                        ],
                      ),
                    ),
                    Text('₹${inv['paid_amount']} / ₹${inv['total_amount']}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            );
          }),
        ],
        const SizedBox(height: 12),
        const Text('Leave Applications',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        const SizedBox(height: 6),
        if (leaves.isEmpty)
          const EduFlowCard(child: Text('No leave requests.'))
        else
          ...leaves.map((item) {
            final lv = item as Map;
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: EduFlowCard(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                          '${lv['leave_type']} · ${lv['start_date']} to ${lv['end_date']} (${lv['reason']})'),
                    ),
                    EduFlowStatusBadge(
                        label: '${lv['status'] ?? ''}'.toUpperCase()),
                  ],
                ),
              ),
            );
          }),
        const SizedBox(height: 12),
        const Text('Issued Certificates & Library',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        const SizedBox(height: 6),
        if (certs.isEmpty && books.isEmpty)
          const EduFlowCard(
              child: Text('No certificates or library records found.'))
        else ...[
          ...certs.map((item) {
            final c = item as Map;
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: EduFlowCard(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.workspace_premium_rounded),
                  title: Text('${c['title']} (${c['certificate_number']})'),
                  subtitle: Text(
                      '${c['certificate_type']} · Issued ${c['issued_date']}'),
                ),
              ),
            );
          }),
          ...books.map((item) {
            final b = item as Map;
            return Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: EduFlowCard(
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.menu_book_rounded),
                  title: Text('${b['book_title']}'),
                  subtitle: Text(
                      'Issued: ${b['issue_date']} · Status: ${b['status']}'),
                ),
              ),
            );
          }),
        ],
      ],
    );
  }

  Widget _buildActivityTab(bool isDark) {
    final activity = (_data?['activity'] as List?) ?? [];
    if (activity.isEmpty) {
      return const Center(child: Text('No activity logs recorded yet.'));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: activity.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final ac = activity[i] as Map;
        return EduFlowCard(
          child: Row(
            children: [
              const Icon(Icons.history_rounded, size: 18),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${ac['action'] ?? ''}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text(
                      '${ac['created_at'] ?? ''}',
                      style: TextStyle(
                          fontSize: 12,
                          color: TierPalette.textSecondary(isDark)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _statChip(String label, String value, bool isDark) {
    return SizedBox(
      width: 155,
      child: EduFlowCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value,
                style:
                    const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const SizedBox(height: 2),
            Text(label,
                style: TextStyle(
                    fontSize: 12, color: TierPalette.textSecondary(isDark))),
          ],
        ),
      ),
    );
  }

  Widget _kv(String k, String v, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(k,
              style: TextStyle(
                  fontSize: 12.5, color: TierPalette.textSecondary(isDark))),
          const SizedBox(width: 12),
          Flexible(
            child: Text(v,
                textAlign: TextAlign.end,
                style: const TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }
}
