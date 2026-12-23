import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:vector_graphics/vector_graphics.dart';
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
import '../widgets/attendance_month_calendar.dart';

class StudentDetailScreen extends StatefulWidget {
  final int studentId;
  final String title;
  final bool canManage;
  final List<dynamic> classes;
  final int initialTab;

  const StudentDetailScreen({
    super.key,
    required this.studentId,
    required this.title,
    this.canManage = false,
    this.classes = const [],
    this.initialTab = 0,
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
    _tabs = TabController(
        length: 5, vsync: this, initialIndex: widget.initialTab.clamp(0, 4));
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
    final body = await showStudentEditForm(
      context,
      student: s,
      classes: _classes,
      onSubmit: (values) async {
        await ApiService().put('/students/${s['id']}', values);
      },
    );
    if (body == null || !mounted) return;
    EduFlowToast.showSuccess(context, 'Student updated.');
    _load();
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
      appBar: AppBar(leading: EduFlowBackButton.maybe(context), 
        title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          if (widget.canManage && s.isNotEmpty && s['class_id'] == null)
            TextButton.icon(
              onPressed: _enrollStudent,
              icon: const EduFlowIcon(Icons.school_outlined, size: 18),
              label: const Text('Enroll'),
            ),
          if (widget.canManage && s.isNotEmpty)
            IconButton(
              onPressed: _editStudent,
              icon: const EduFlowIcon(Icons.edit_outlined),
              tooltip: 'Edit Student',
            ),
          IconButton(
            onPressed: _load,
            icon: const EduFlowIcon(Icons.refresh_rounded),
            tooltip: 'Refresh',
          ),
        ],
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            _tab(Icons.person_outline_rounded, 'Profile & Parent'),
            _tab(Icons.assignment_outlined, 'Exams & Missed'),
            _tab(Icons.calendar_month_outlined, 'Attendance'),
            _tab(Icons.receipt_long_outlined, 'Fees & Docs'),
            _tab(Icons.history_rounded, 'Activity'),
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

  Tab _tab(IconData icon, String label) => Tab(
        height: 48,
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          EduFlowIcon(icon, size: 18),
          const SizedBox(width: 7),
          Text(label),
        ]),
      );

  String _value(dynamic value) {
    final str = value?.toString().trim() ?? '';
    return str.isEmpty ? '—' : str;
  }

  String _amount(dynamic value) => value == null ? '—' : '₹${_value(value)}';

  Widget _section(
      BuildContext context, String title, IconData icon, List<Widget> rows) {
    final cs = Theme.of(context).colorScheme;
    return EduFlowCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        EduFlowIcon(icon, color: cs.primary, size: 20),
        const SizedBox(width: 9),
        Expanded(
            child: Text(title,
                style: Theme.of(context)
                    .textTheme
                    .titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800))),
      ]),
      const SizedBox(height: 8),
      for (var i = 0; i < rows.length; i++) ...[
        if (i > 0)
          Divider(height: 1, color: cs.outlineVariant.withValues(alpha: .6)),
        rows[i],
      ],
    ]));
  }

  Widget _buildProfileTab(bool isDark) {
    final auth = context.read<AuthProvider>();
    final s = (_data?['student'] as Map?)?.cast<String, dynamic>() ?? {};
    final att = (_data?['attendance'] as Map?)?.cast<String, dynamic>() ?? {};
    final fees = (_data?['fees'] as Map?)?.cast<String, dynamic>() ?? {};
    final taken = _data?['exams_taken'] as List?;
    final missed = _data?['exams_missed'] as List?;
    final cs = Theme.of(context).colorScheme;
    final name = _value(s['full_name'] ?? widget.title);
    final nameParts =
        name.split(RegExp(r'\s+')).where((p) => p.isNotEmpty).take(2);
    final initials =
        nameParts.map((p) => p.characters.first.toUpperCase()).join();
    final admNo = _value(s['admission_number'] ?? s['roll_number']);
    final serial = HierarchyAdapter.generateCredentialSerial(
      orgSlug: auth.org?.slug ?? 'EDU',
      admissionOrRoll:
          admNo == '—' ? 'ADM-${s['id'] ?? widget.studentId}' : admNo,
      kind: 'IDC',
    );
    final classLabel = s['class_name'] == null
        ? (s['class_id'] == null
            ? 'Not Enrolled Yet'
            : 'Class details unavailable')
        : '${s['class_name']}${s['shift_name'] != null ? ' · ${s['shift_name']}' : ''}';

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        key: const PageStorageKey('student-profile'),
        padding: const EdgeInsets.all(16),
        children: [
          EduFlowCard(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                      child: CircleAvatar(
                    key: const ValueKey('student-profile-avatar'),
                    radius: 44,
                    backgroundColor: cs.primaryContainer,
                    foregroundColor: cs.onPrimaryContainer,
                    child: Text(initials,
                        style: const TextStyle(
                            fontSize: 30, fontWeight: FontWeight.w800)),
                  )),
                  const SizedBox(height: 12),
                  Text(name,
                      textAlign: TextAlign.center,
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text(classLabel,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: cs.onSurfaceVariant)),
                  const SizedBox(height: 10),
                  if (s['status'] != null)
                    Center(
                        child: EduFlowStatusBadge(
                            label: _value(s['status']).toUpperCase())),
                  const SizedBox(height: 16),
                  Divider(color: cs.outlineVariant, height: 1),
                  const SizedBox(height: 12),
                  Row(children: [
                    EduFlowIcon(Icons.badge_outlined,
                        color: cs.primary, size: 20),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text('Student identity',
                              style: Theme.of(context)
                                  .textTheme
                                  .titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w800)),
                          if (auth.org?.name != null)
                            Text(auth.org!.name,
                                style: TextStyle(
                                    color: cs.onSurfaceVariant, fontSize: 12)),
                        ])),
                  ]),
                  _kv('Admission / Roll No.', admNo, isDark,
                      icon: Icons.numbers_rounded),
                  _kv('Credential serial', serial, isDark,
                      icon: Icons.qr_code_2_rounded),
                ]),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(builder: (context, constraints) {
            final width = constraints.maxWidth;
            final columns = width >= 630
                ? 4
                : (MediaQuery.textScalerOf(context).scale(14) > 23 ? 1 : 2);
            final cell = (width - (columns - 1) * 8) / columns;
            return Wrap(spacing: 8, runSpacing: 8, children: [
              _statChip(
                  'Attendance',
                  att['rate_percent'] == null ? '—' : '${att['rate_percent']}%',
                  Icons.fact_check_outlined,
                  cell,
                  isDark),
              _statChip('Exams Taken', _value(taken?.length),
                  Icons.assignment_turned_in_outlined, cell, isDark),
              _statChip('Exams Missed', _value(missed?.length),
                  Icons.event_busy_outlined, cell, isDark),
              _statChip('Fee Due', _amount(fees['balance_due']),
                  Icons.account_balance_wallet_outlined, cell, isDark),
            ]);
          }),
          const SizedBox(height: 12),
          _section(context, 'Student details', Icons.person_outline_rounded, [
            _kv(
                'Studying Class',
                _value(s['class_name'] ??
                    (s['class_id'] == null ? 'Not Enrolled' : null)),
                isDark,
                icon: Icons.school_outlined),
            _kv('Shift', _value(s['shift_name']), isDark,
                icon: Icons.schedule_outlined),
            _kv('Roll Number', _value(s['roll_number']), isDark,
                icon: Icons.tag_rounded),
            _kv('Admission No.', _value(s['admission_number']), isDark,
                icon: Icons.confirmation_number_outlined),
            _kv('Admission Date', _value(s['admission_date']), isDark,
                icon: Icons.event_outlined),
            _kv('Date of birth', _value(s['dob']), isDark,
                icon: Icons.cake_outlined),
            _kv('Gender', _value(s['gender']), isDark, icon: Icons.wc_rounded),
            _kv('Blood Group', _value(s['blood_group']), isDark,
                icon: Icons.bloodtype_outlined),
            _kv('Status', _value(s['status']).toUpperCase(), isDark,
                icon: Icons.verified_user_outlined),
          ]),
          const SizedBox(height: 12),
          _section(
              context, 'Contact information', Icons.contact_mail_outlined, [
            _kv('Email', _value(s['email']), isDark,
                icon: Icons.mail_outline_rounded),
            _kv('Phone', _value(s['phone']), isDark,
                icon: Icons.phone_outlined),
            _kv('Address', _value(s['address']), isDark,
                icon: Icons.location_on_outlined),
          ]),
          const SizedBox(height: 12),
          _section(context, 'Parent / Guardian Contact',
              Icons.family_restroom_outlined, [
            _kv('Parent Name', _value(s['parent_name']), isDark,
                icon: Icons.supervisor_account_outlined),
            _kv('Parent Phone', _value(s['parent_phone']), isDark,
                icon: Icons.contact_phone_outlined),
            _kv('Parent Email', _value(s['parent_email']), isDark,
                icon: Icons.alternate_email_rounded),
          ]),
        ],
      ),
    );
  }

  Widget _emptyState(String illustration, String title, String detail) {
    final cs = Theme.of(context).colorScheme;
    return EduFlowCard(
        child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(children: [
        SizedBox(
            width: 100,
            height: 74,
            child: VectorGraphic(
              loader: AssetBytesLoader(
                  'assets/illustrations/student/$illustration.svg.vec'),
              fit: BoxFit.contain,
            )),
        const SizedBox(height: 8),
        Text(title,
            textAlign: TextAlign.center,
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text(detail,
            textAlign: TextAlign.center,
            style: TextStyle(color: cs.onSurfaceVariant, fontSize: 12)),
      ]),
    ));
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
          _emptyState('missed', 'No missed exams found.',
              'Missed exam records will appear here when available.')
        else
          ...missed.map((item) {
            final m = item as Map;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: EduFlowCard(
                child: Row(
                  children: [
                    const EduFlowIcon(Icons.warning_amber_rounded,
                        color: Color(0xFFEF4444)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              '${_value(m['exam_name'])} · ${_value(m['subject_name'])}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w700)),
                          Text(
                            'Date: ${_value(m['exam_date'])} · ${_value(m['start_time'])}–${_value(m['end_time'])}',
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
          _emptyState('exams', 'No exam marks recorded yet.',
              'Published marks and grades will appear here.')
        else
          ...taken.map((item) {
            final g = item as Map;
            final marks =
                double.tryParse(g['marks_obtained']?.toString() ?? '');
            final pass = double.tryParse(g['passing_marks']?.toString() ?? '');
            final passed = marks != null && pass != null ? marks >= pass : null;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: EduFlowCard(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                              '${_value(g['exam_name'])} · ${_value(g['subject_name'])}',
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
                          '${_value(g['marks_obtained'])} / ${_value(g['max_marks'])}',
                          style: const TextStyle(
                              fontWeight: FontWeight.w800, fontSize: 14),
                        ),
                        if (passed != null)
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
    final rate = att['rate_percent'] == null
        ? null
        : HierarchyAdapter.asDouble(att['rate_percent']);
    final rateColor = rate == null
        ? Theme.of(context).colorScheme.onSurfaceVariant
        : EduFlowColorHelper.attendanceRateColor(rate);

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
                  const Expanded(
                      child: Text('Attendance Summary',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 14))),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: rateColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      att['rate_percent'] == null
                          ? '—'
                          : '${att['rate_percent']}%',
                      style: TextStyle(
                        color: rateColor,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _kv('Total Marked Days', _value(att['total_days']), isDark,
                  icon: Icons.date_range_outlined),
              _kv('Present', _value(att['present']), isDark,
                  icon: Icons.check_circle_outline_rounded),
              _kv('Absent', _value(att['absent']), isDark,
                  icon: Icons.cancel_outlined),
              _kv('Late', _value(att['late']), isDark,
                  icon: Icons.timelapse_rounded),
              _kv('Excused', _value(att['excused']), isDark,
                  icon: Icons.event_available_outlined),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (history.isEmpty)
          Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('No attendance records yet.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant))),
        AttendanceMonthCalendar(
            approvedLeaves: ((_data?['leaves'] as List?) ?? [])
                .whereType<Map>()
                .map((row) => Map<String, dynamic>.from(row))
                .toList(),
            records: history
                .whereType<Map>()
                .map((row) => Map<String, dynamic>.from(row))
                .toList()),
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
              _kv('Total Invoiced', _amount(fees['total_invoiced']), isDark,
                  icon: Icons.receipt_outlined),
              _kv('Total Paid', _amount(fees['total_paid']), isDark,
                  icon: Icons.payments_outlined),
              _kv('Balance Due', _amount(fees['balance_due']), isDark,
                  icon: Icons.account_balance_wallet_outlined),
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
                    const SizedBox(width: 8),
                    Flexible(
                        child: Text(
                            '${_amount(inv['paid_amount'])} / ${_amount(inv['total_amount'])}',
                            textAlign: TextAlign.end,
                            style:
                                const TextStyle(fontWeight: FontWeight.w700))),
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
                  leading: const EduFlowIcon(Icons.workspace_premium_rounded),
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
                  leading: const EduFlowIcon(Icons.menu_book_rounded),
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
      return ListView(padding: const EdgeInsets.all(16), children: [
        _emptyState('activity', 'No activity logs recorded yet.',
            'Recorded changes to this student will appear here.')
      ]);
    }
    final cs = Theme.of(context).colorScheme;
    return ListView.separated(
      key: const PageStorageKey('student-activity'),
      padding: const EdgeInsets.all(16),
      itemCount: activity.length,
      separatorBuilder: (_, __) => Divider(height: 1, color: cs.outlineVariant),
      itemBuilder: (_, i) {
        final ac = activity[i] as Map;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                  color: cs.primaryContainer, shape: BoxShape.circle),
              child: EduFlowIcon(Icons.history_rounded,
                  size: 18, color: cs.onPrimaryContainer),
            ),
            const SizedBox(width: 12),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(_value(ac['action']),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(_value(ac['created_at']),
                      style:
                          TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                ])),
          ]),
        );
      },
    );
  }

  Widget _statChip(
      String label, String value, IconData icon, double width, bool isDark) {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      width: width,
      child: EduFlowCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          EduFlowIcon(icon, color: cs.primary, size: 18),
          const SizedBox(height: 8),
          Text(value,
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 3),
          Text(label,
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
        ]),
      ),
    );
  }

  Widget _kv(String k, String v, bool isDark, {IconData? icon}) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (icon != null) ...[
          if (const ['Phone', 'Email', 'Parent Phone', 'Parent Email']
              .contains(k))
            EduFlowContactGlyph(
                parent: k.startsWith('Parent'),
                email: k.endsWith('Email'),
                color: cs.onSurfaceVariant)
          else if (k == 'Parent Name')
            EduFlowGlyph(
                name: 'UserGroup', size: 20, color: cs.onSurfaceVariant)
          else
            EduFlowIcon(icon, size: 20, color: cs.onSurfaceVariant),
          const SizedBox(width: 8),
        ],
        Expanded(
            flex: 4,
            child: Text(k,
                style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant))),
        const SizedBox(width: 10),
        Expanded(
            flex: 6,
            child: Text(v,
                textAlign: TextAlign.end,
                style: const TextStyle(
                    fontSize: 12.5, fontWeight: FontWeight.w600))),
      ]),
    );
  }
}
