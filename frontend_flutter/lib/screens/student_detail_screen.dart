import '../widgets/eduflow_identity_banner.dart';
import '../core/responsive_layout.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import '../widgets/eduflow_value_bar.dart';
import '../widgets/eduflow_record_title.dart';
import '../widgets/eduflow_pull_refresh.dart';
import '../state/hierarchy_provider.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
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
import '../widgets/student_personal_fields.dart';
import '../widgets/student_documents_card.dart';
import '../widgets/student_registration_wizard.dart';
import '../widgets/attendance_month_calendar.dart';
import '../widgets/read_only_record_page.dart';

class StudentDetailScreen extends StatefulWidget {
  final int studentId;
  final String title;
  final bool canManage;
  final List<dynamic> classes;
  final int initialTab;
  final Object? titleHeroTag;

  const StudentDetailScreen({
    super.key,
    required this.studentId,
    required this.title,
    this.canManage = false,
    this.classes = const [],
    this.initialTab = 0,
    this.titleHeroTag,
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
  bool _archiving = false;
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
      shifts: context.read<HierarchyProvider?>()?.shifts ?? const [],
      onSubmit: (values) async {
        final response = await ApiService().put('/students/${s['id']}', values);
        verifyStudentAddressUpdate(values, response);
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

  Future<void> _archiveRecord(String name) async {
    final auth = context.read<AuthProvider?>();
    if (!widget.canManage ||
        auth == null ||
        !auth.hasPermission('students.manage') ||
        _archiving) return;
    final scope = (auth.user?.id, auth.org?.id, auth.slug, auth.activeCampusId);
    bool allowed() {
      if (!mounted) return false;
      final current = context.read<AuthProvider?>();
      return current != null &&
          current.hasPermission('students.manage') &&
          (
                current.user?.id,
                current.org?.id,
                current.slug,
                current.activeCampusId
              ) ==
              scope;
    }

    setState(() => _archiving = true);
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Archive student?'),
          content: Text(
              'Archive $name? Their login is disabled, but attendance, marks, fee invoices and documents are retained. This is not permanent deletion.'),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            FilledButton.icon(
                style: FilledButton.styleFrom(
                    backgroundColor: Theme.of(ctx).colorScheme.error,
                    foregroundColor: Theme.of(ctx).colorScheme.onError),
                onPressed: () => Navigator.pop(ctx, true),
                icon: const EduFlowIcon(Icons.archive_outlined),
                label: const Text('Archive student')),
          ],
        ),
      );
      if (confirmed != true || !allowed()) return;
      final result = await ApiService().delete('/students/${widget.studentId}');
      if (!allowed()) return;
      if (result is Map && result['archived'] == false)
        throw StateError('Archive not confirmed');
      EduFlowToast.showSuccess(context, 'Student archived.');
      await HierarchyProvider.maybeOf(context, listen: false)
          ?.refreshAll(force: true);
      if (allowed() && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      } else if (allowed()) {
        await _load();
      }
    } catch (e) {
      if (mounted) EduFlowToast.showError(context, friendlyError(e));
    } finally {
      if (mounted) setState(() => _archiving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final s = (_data?['student'] as Map?)?.cast<String, dynamic>() ?? {};
    final name = (s['full_name'] ?? widget.title).toString();

    return Scaffold(
      appBar: AppBar(
        leading: EduFlowBackButton.maybe(context),
        toolbarHeight: MediaQuery.textScalerOf(context).scale(16) > 20
            ? 78
            : EduFlowResponsive.headerHeight(MediaQuery.sizeOf(context).width),
        title: EduFlowRecordTitle(
            title: name,
            maxLines: 2,
            tag: widget.titleHeroTag,
            style: Theme.of(context)
                .textTheme
                .titleLarge!
                .copyWith(fontWeight: FontWeight.w700)),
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
              style: eduFlowDetailActionStyle(context),
            ),
          if (widget.canManage &&
              (context
                      .watch<AuthProvider?>()
                      ?.hasPermission('students.manage') ??
                  false) &&
              s.isNotEmpty &&
              s['status'] != 'archived')
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 4, end: 8),
              child: IconButton(
                onPressed: _archiving ? null : () => _archiveRecord(name),
                icon: const EduFlowIcon(Icons.archive_outlined),
                tooltip: 'Delete / archive',
                style: eduFlowDetailActionStyle(context),
              ),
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
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: EduFlowResponsive.recordMaxWidth),
          child: EduFlowPullRefresh(
            onRefresh: _load,
            enabled: !_loading && !_archiving,
            child: _loading
                ? const Center(child: EduFlowLoadingIndicator())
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
          ),
        ),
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

  String _humanDate(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return _value(value);
    return DateFormat.yMMMd(Localizations.localeOf(context).toLanguageTag())
        .format(date.toLocal());
  }

  String _humanStatus(dynamic value) {
    final text = _value(value).replaceAll('_', ' ');
    return text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
  }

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

    return ListView(
      key: const PageStorageKey('student-profile'),
      padding: const EdgeInsets.all(16),
      children: [
        EduFlowCard(
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            EduFlowIdentityBanner(
              role: 'Student',
              title: widget.titleHeroTag == null ? name : null,
              subtitle: classLabel,
              status: s['status'] == null
                  ? null
                  : _value(s['status']).toUpperCase(),
              avatar: CircleAvatar(
                key: const ValueKey('student-profile-avatar'),
                radius: 32,
                backgroundColor: cs.primaryContainer,
                foregroundColor: cs.onPrimaryContainer,
                child: Text(initials,
                    style: const TextStyle(
                        fontSize: 23, fontWeight: FontWeight.w800)),
              ),
            ),
            const SizedBox(height: 16),
            Divider(color: cs.outlineVariant, height: 1),
            const SizedBox(height: 12),
            Row(children: [
              EduFlowIcon(Icons.badge_outlined, color: cs.primary, size: 20),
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
          final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
          final columns =
              width >= 660 * scale ? 3 : (width >= 300 * scale ? 2 : 1);
          final cell = (width - (columns - 1) * 8) / columns;
          final rate = num.tryParse('${att['rate_percent']}');
          final validRate =
              rate != null && rate.isFinite && rate >= 0 && rate <= 100;
          final examCount = taken == null || missed == null
              ? null
              : taken.length + missed.length;
          final takenShare = examCount == null || examCount == 0
              ? null
              : taken!.length / examCount;
          final stats = <Widget>[
            _statChip('Attendance', validRate ? '${att['rate_percent']}%' : '—',
                Icons.fact_check_outlined, cell, isDark,
                tab: 2,
                fraction: validRate ? rate.toDouble() / 100 : null,
                ring: true),
            _statChip(
                'Exams taken / missed',
                taken == null || missed == null
                    ? '—'
                    : '${taken.length} taken · ${missed.length} missed',
                Icons.assignment_turned_in_outlined,
                cell,
                isDark,
                tab: 1,
                fraction: takenShare),
            _statChip(
                'Fee due',
                _amount(fees['balance_due']),
                Icons.account_balance_wallet_outlined,
                columns == 2 ? width : cell,
                isDark,
                tab: 3),
          ];
          return Column(children: [
            for (var start = 0; start < stats.length; start += columns) ...[
              if (start > 0) const SizedBox(height: 8),
              IntrinsicHeight(
                  child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                    for (var i = start;
                        i < (start + columns).clamp(0, stats.length);
                        i++) ...[
                      if (i > start) const SizedBox(width: 8),
                      Expanded(child: stats[i]),
                    ],
                  ])),
            ],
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
          _kv('Admission Date', _humanDate(s['admission_date']), isDark,
              icon: Icons.event_outlined),
          _kv('Date of birth', _humanDate(s['dob']), isDark,
              icon: Icons.cake_outlined),
          _kv('Gender', _humanStatus(s['gender']), isDark,
              icon: Icons.wc_rounded),
          _kv('Blood Group', _value(s['blood_group']), isDark,
              icon: Icons.bloodtype_outlined),
          _kv('Status', _value(s['status']).toUpperCase(), isDark,
              icon: Icons.verified_user_outlined),
        ]),
        const SizedBox(height: 12),
        _section(context, 'Contact information', Icons.contact_mail_outlined, [
          _kv('Email', _value(s['email']), isDark,
              icon: Icons.mail_outline_rounded),
          _kv('Phone', _value(s['phone']), isDark, icon: Icons.phone_outlined),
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                                '${_value(g['exam_name'])} · ${_value(g['subject_name'])}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700)),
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
                    ]),
                    if (EduFlowValueBar.fraction(
                            g['marks_obtained'], g['max_marks']) !=
                        null) ...[
                      const SizedBox(height: 12),
                      EduFlowDotMeter(
                          fraction: EduFlowValueBar.fraction(
                              g['marks_obtained'], g['max_marks'])!,
                          label: 'Marks obtained',
                          color: passed == false
                              ? Theme.of(context).colorScheme.error
                              : Theme.of(context).colorScheme.primary),
                    ],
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
    final rateFraction = EduFlowValueBar.fraction(att['rate_percent'], 100);
    final rateColor = rateFraction == null
        ? Theme.of(context).colorScheme.onSurfaceVariant
        : EduFlowColorHelper.attendanceRateColor(rateFraction * 100);
    final cs = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        EduFlowCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (rateFraction != null) ...[
                    _StudentAttendanceRing(
                        fraction: rateFraction, color: rateColor),
                    const SizedBox(width: 16),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Attendance Summary',
                            style: TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 14)),
                        const SizedBox(height: 6),
                        Text(
                          rateFraction == null
                              ? '—'
                              : '${att['rate_percent']}%',
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(
                                color: rateColor,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        Text(
                          rateFraction == null
                              ? 'Attendance rate unavailable'
                              : 'Attendance rate',
                          style: TextStyle(
                              color: cs.onSurfaceVariant, fontSize: 12),
                        ),
                      ],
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
                onTap: () => showReadOnlyRecord(context,
                    heading: 'Invoice details',
                    title: _value(inv['title'] ?? inv['invoice_number']),
                    icon: Icons.receipt_outlined,
                    metricLabel: 'Balance due',
                    fields: {
                      'Invoice number': inv['invoice_number'],
                      'Total invoiced': _amount(inv['total_amount']),
                      'Paid': _amount(inv['paid_amount']),
                      'Balance due': inv['total_amount'] is num &&
                              inv['paid_amount'] is num
                          ? _amount((inv['total_amount'] as num) -
                              (inv['paid_amount'] as num))
                          : null,
                      'Due date': _humanDate(inv['due_date']),
                      'Status': _humanStatus(inv['status']),
                    }),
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
                          Text('Due: ${_humanDate(inv['due_date'])}',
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
                onTap: () => showReadOnlyRecord(context,
                    heading: 'Leave details',
                    title: _humanStatus(lv['leave_type']),
                    icon: Icons.event_note_outlined,
                    fields: {
                      'From': _humanDate(lv['start_date']),
                      'To': _humanDate(lv['end_date']),
                      'Reason': lv['reason'],
                      'Status': _humanStatus(lv['status']),
                    }),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                          '${_humanStatus(lv['leave_type'])} · ${_humanDate(lv['start_date'])} to ${_humanDate(lv['end_date'])}'),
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
                  onTap: () => showReadOnlyRecord(context,
                      heading: 'Certificate details',
                      title: _value(c['title']),
                      icon: Icons.workspace_premium_rounded,
                      fields: {
                        'Certificate number': c['certificate_number'],
                        'Type': _humanStatus(c['certificate_type']),
                        'Issued on': _humanDate(c['issued_date']),
                      }),
                  trailing: const EduFlowIcon(Icons.chevron_right_rounded),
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
                  onTap: () => showReadOnlyRecord(context,
                      heading: 'Library loan details',
                      title: _value(b['book_title']),
                      icon: Icons.menu_book_rounded,
                      fields: {
                        'Issued on': _humanDate(b['issue_date']),
                        'Due date': _humanDate(b['due_date']),
                        'Returned on': _humanDate(b['return_date']),
                        'Status': _humanStatus(b['status']),
                      }),
                  trailing: const EduFlowIcon(Icons.chevron_right_rounded),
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
        final action = _value(ac['action']);
        final icon = action.toLowerCase().contains('attendance')
            ? Icons.fact_check_outlined
            : action.toLowerCase().contains('coursework')
                ? Icons.assignment_outlined
                : Icons.history_rounded;
        return InkWell(
            onTap: () => showReadOnlyRecord(context,
                heading: 'Activity details',
                title: action,
                icon: icon,
                fields: {'Recorded on': _humanDate(ac['created_at'])}),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                      color: cs.primaryContainer, shape: BoxShape.circle),
                  child:
                      EduFlowIcon(icon, size: 18, color: cs.onPrimaryContainer),
                ),
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(_value(ac['action']),
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(_humanDate(ac['created_at']),
                          style: TextStyle(
                              fontSize: 12, color: cs.onSurfaceVariant)),
                    ])),
                const EduFlowIcon(Icons.chevron_right_rounded),
              ]),
            ));
      },
    );
  }

  Widget _statChip(
      String label, String value, IconData icon, double width, bool isDark,
      {required int tab, double? fraction, bool ring = false}) {
    final cs = Theme.of(context).colorScheme;
    final reduce = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    return SizedBox(
      width: width,
      child: Semantics(
        button: true,
        label: '$label, $value. View details',
        excludeSemantics: true,
        onTap: () => _tabs.animateTo(tab,
            duration:
                reduce ? Duration.zero : const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic),
        child: EduFlowCard(
          onTap: () => _tabs.animateTo(tab,
              duration:
                  reduce ? Duration.zero : const Duration(milliseconds: 250),
              curve: Curves.easeOutCubic),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              if (ring && fraction != null)
                SizedBox.square(
                    dimension: 28,
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: fraction),
                      duration: reduce
                          ? Duration.zero
                          : const Duration(milliseconds: 650),
                      curve: Curves.easeOutCubic,
                      builder: (_, value, __) => CircularProgressIndicator(
                          value: value,
                          strokeWidth: 4,
                          backgroundColor: cs.outlineVariant,
                          color: cs.primary,
                          strokeCap: StrokeCap.round),
                    ))
              else
                EduFlowIcon(icon, color: cs.primary, size: 20),
              const Spacer(),
              EduFlowIcon(Icons.chevron_right_rounded,
                  color: cs.onSurfaceVariant, size: 18),
            ]),
            const SizedBox(height: 10),
            Text(value,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 3),
            Text(label,
                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
            if (!ring && fraction != null) ...[
              const SizedBox(height: 12),
              EduFlowDotMeter(
                  fraction: fraction,
                  label: 'Exams taken share',
                  color: cs.primary),
            ],
          ]),
        ),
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

/// Fixed-count visual scale with fractional fill; the numeric marks remain
/// the source of truth. Each segment is a scale division, not an exam.
/// One compact ring for the actual recorded attendance rate.
class _StudentAttendanceRing extends StatelessWidget {
  const _StudentAttendanceRing({
    required this.fraction,
    required this.color,
  });

  final double fraction;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final reduced = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: 66,
        child: Stack(
          alignment: Alignment.center,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: fraction),
              duration:
                  reduced ? Duration.zero : const Duration(milliseconds: 740),
              curve: Curves.easeOutCubic,
              builder: (_, progress, __) => SizedBox.expand(
                child: CircularProgressIndicator(
                  value: progress,
                  strokeWidth: 6,
                  strokeCap: StrokeCap.round,
                  backgroundColor: cs.outlineVariant,
                  color: color,
                ),
              ),
            ),
            EduFlowIcon(Icons.calendar_month_outlined, size: 24, color: color),
          ],
        ),
      ),
    );
  }
}
