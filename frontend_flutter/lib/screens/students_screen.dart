import 'package:eduflow_app/widgets/eduflow_scroll_fab.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'dart:async';
import '../widgets/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
import '../core/friendly_error.dart';
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';
import '../state/auth_provider.dart';
import '../state/hierarchy_provider.dart';
import '../widgets/api_error_notice.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/student_edit_form.dart';
import '../widgets/student_bulk_import_sheet.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/eduflow_thin_scrollbar.dart';
import '../widgets/eduflow_paginator.dart';
import '../widgets/record_feedback_motion.dart';
import '../widgets/student_registration_wizard.dart';
import '../widgets/tier_architecture_widgets.dart';
import 'student_detail_screen.dart';

class StudentsScreen extends StatefulWidget {
  const StudentsScreen({super.key});

  @override
  State<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends State<StudentsScreen> {
  List<dynamic> _students = [];
  List<dynamic> _classes = [];
  AcademicWing _selectedWing = AcademicWing.general;
  int? _selectedClassId;
  String _searchQuery = '';
  int _page = 0, _pageSize = 20;
  bool _isLoading = true;
  String? _error;
  bool _requiresSignIn = false;
  Timer? _searchDebounce;
  bool? _activeRoute;
  DateTime? _hierarchyStamp;
  int _requestSerial = 0;
  final Set<int> _archiving = {};
  final Set<int> _removing = {};
  final Map<int, int> _shine = {};

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = TickerMode.of(context);
    final stamp =
        HierarchyProvider.maybeOf(context, listen: false)?.lastSyncedAt;
    if (_activeRoute == false && active && stamp != _hierarchyStamp) {
      // Dashboard admission can update the directory while it is retained.
      // Refresh on reentry only when the shared snapshot changed.
      unawaited(_loadData());
    }
    _activeRoute = active;
    if (active) _hierarchyStamp = stamp;
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    super.dispose();
  }

  void _onSearch(String value) {
    _searchQuery = value.trim();
    _page = 0;
    _searchDebounce?.cancel();
    ++_requestSerial;
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) _loadData();
    });
  }

  Future<void> _loadData({int? archivedId, int? editedId}) async {
    if (!mounted) return;
    final request = ++_requestSerial,
        classId = _selectedClassId,
        query = _searchQuery;
    setState(() {
      _isLoading = true;
      _error = null;
      _requiresSignIn = false;
    });
    try {
      final classRes = await ApiService().get('/classes');
      final studRes = await ApiService().get('/students', queryParams: {
        if (classId != null) 'class_id': classId,
        if (query.isNotEmpty) 'search': query,
      });

      if (!mounted || request != _requestSerial) return;
      final next = studRes is List ? studRes : <dynamic>[];
      final archivedGone = archivedId != null &&
          _students
              .whereType<Map>()
              .any((s) => HierarchyAdapter.asInt(s['id']) == archivedId) &&
          !next
              .whereType<Map>()
              .any((s) => HierarchyAdapter.asInt(s['id']) == archivedId);
      // Only animate removal if the authoritative refreshed list really excludes
      // the archived record. Retained archive rows instead receive update shine.
      if (archivedGone) {
        final delay = RecordFeedbackMotion.removalDelay(context);
        setState(() => _removing.add(archivedId!));
        if (delay > Duration.zero) await Future<void>.delayed(delay);
        if (!mounted) return;
        _removing.remove(archivedId);
        if (request != _requestSerial) return;
      }
      setState(() {
        _classes = classRes is List ? classRes : [];
        _students = next;
        final changedId = editedId ?? (archivedGone ? null : archivedId);
        if (changedId != null) _shine[changedId] = (_shine[changedId] ?? 0) + 1;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || request != _requestSerial) return;
      setState(() {
        _error = friendlyError(e);
        _requiresSignIn = e is ApiException && e.statusCode == 401;
        _isLoading = false;
      });
    }
  }

  Future<void> _showAdmitDialog({Map<String, dynamic>? existingStudent}) async {
    if (!context.read<AuthProvider>().hasPermission('students.manage')) return;
    final changed = await showStudentRegistrationWizard(
      context,
      classes: _classes,
      existingStudent: existingStudent,
    );
    if (!changed || !mounted) return;
    await _loadData();
    if (!mounted) return;
    await HierarchyProvider.maybeOf(context, listen: false)
        ?.refreshAll(force: true);
  }

  Future<void> _showBulkImportDialog() async {
    if (!context.read<AuthProvider>().hasPermission('students.manage')) return;
    final result = await showStudentBulkImport(context);
    if (result == null || !mounted) return;
    EduFlowToast.showSuccess(context,
        'Imported ${result['imported'] ?? 0} student(s) (${result['skipped'] ?? 0} skipped).');
    await _loadData();
    if (mounted)
      await HierarchyProvider.maybeOf(context, listen: false)
          ?.refreshAll(force: true);
  }

  Future<void> _editStudent(Map<String, dynamic> s) async {
    if (!context.read<AuthProvider>().hasPermission('students.manage')) return;
    final sid = HierarchyAdapter.asInt(s['id']);
    if (sid == null) return;
    final data = await showStudentEditForm(context,
        student: s, classes: _classes, onSubmit: (values) async {
      await ApiService().put('/students/$sid', values);
    });
    if (data == null || !mounted) return;
    EduFlowToast.showSuccess(context, 'Student updated.');
    await _loadData(editedId: sid);
  }

  Future<void> _archiveStudent(Map<String, dynamic> student) async {
    if (!context.read<AuthProvider>().hasPermission('students.manage')) return;
    final id = HierarchyAdapter.asInt(student['id']);
    if (id == null || !_archiving.add(id)) return;
    try {
      final name = (student['full_name'] ?? 'this student').toString();
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('Delete / archive student?'),
                  content: Text(
                      'Archive $name? Their login is disabled, but attendance, marks, fee invoices and documents are retained. This is not permanent deletion.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel')),
                    FilledButton(
                        style: FilledButton.styleFrom(
                            backgroundColor: Theme.of(ctx).colorScheme.error,
                            foregroundColor: Theme.of(ctx).colorScheme.onError),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Archive student'))
                  ]));
      if (confirmed != true ||
          !mounted ||
          !context.read<AuthProvider>().hasPermission('students.manage'))
        return;
      final result = await ApiService().delete('/students/$id');
      if (!mounted) return;
      final open = result is Map ? result['open_invoices'] : null;
      final suffix =
          open is num && open > 0 ? ' $open open invoice(s) retained.' : '';
      EduFlowToast.showSuccess(context, 'Student archived.$suffix');
      await _loadData(archivedId: id);
      if (mounted)
        await HierarchyProvider.maybeOf(context, listen: false)
            ?.refreshAll(force: true);
    } catch (e) {
      if (mounted) EduFlowToast.showError(context, friendlyError(e));
    } finally {
      _archiving.remove(id);
    }
  }

  Future<void> _openStudentRecord(int id, String name, bool canManage) async {
    final reduced = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final sign = Directionality.of(context) == TextDirection.rtl ? -1.0 : 1.0;
    await Navigator.push(
        context,
        PageRouteBuilder<void>(
          transitionDuration:
              reduced ? Duration.zero : const Duration(milliseconds: 260),
          reverseTransitionDuration:
              reduced ? Duration.zero : const Duration(milliseconds: 220),
          pageBuilder: (_, __, ___) => StudentDetailScreen(
              studentId: id,
              title: name,
              canManage: canManage,
              classes: _classes),
          transitionsBuilder: (_, animation, __, child) => reduced
              ? child
              : SlideTransition(
                  position:
                      Tween<Offset>(begin: Offset(sign, 0), end: Offset.zero)
                          .chain(CurveTween(curve: Curves.easeInOutCubic))
                          .animate(animation),
                  child: child),
        ));
    if (mounted) await _loadData();
  }

  void _openStudent360Sheet(Map<String, dynamic> s, bool canManage) {
    final auth = context.read<AuthProvider>();
    final orgName = auth.org?.name ?? 'EduFlow Institution';
    final orgSlug = auth.org?.slug ?? 'EDU';
    final admNo = HierarchyAdapter.asStr(
      s['admission_number'] ?? s['roll_number'],
      'ADM-${s['id']}',
    );
    final serial = HierarchyAdapter.generateCredentialSerial(
      orgSlug: orgSlug,
      admissionOrRoll: admNo,
      kind: 'IDC',
    );
    final classLabel =
        '${s['class_name'] ?? 'Assigned Batch'}${s['shift_name'] != null ? ' · ${s['shift_name']}' : ''}';

    showEduFlowPage(
      context: context,
      builder: (ctx) => EduFlowFormSheet(
        title: s['full_name'] ?? 'Student Profile',
        subtitle: 'Tier 6 · Student 360° Record & Digital Credential',
        icon: Icons.badge_rounded,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DigitalIdAndCertificateCard(
              mode: 'id_card',
              institutionName: orgName,
              studentName: s['full_name'] ?? 'Student',
              classLabel: classLabel,
              admissionNumber: admNo,
              serialNumber: serial,
              bloodGroup: s['blood_group']?.toString(),
              emergencyContact: s['phone']?.toString(),
            ),
            const SizedBox(height: 16),
            const Text(
              'Enrollment & Guardian Details',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            const SizedBox(height: 8),
            _kvRow('Email', '${s['email'] ?? '—'}'),
            _kvRow('Roll Number', '${s['roll_number'] ?? '—'}'),
            _kvRow('Parent / Guardian', '${s['parent_name'] ?? '—'}'),
            _kvRow('Parent Phone', '${s['parent_phone'] ?? s['phone'] ?? '—'}'),
            _kvRow('Status', '${s['status'] ?? 'active'}'.toUpperCase()),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          if (canManage) ...[
            if (s['class_id'] == null) ...[
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(ctx);
                  _showAdmitDialog(existingStudent: s);
                },
                icon: const EduFlowIcon(Icons.school_outlined, size: 17),
                label: const Text('Enroll'),
              ),
            ],
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: () {
                Navigator.pop(ctx);
                _editStudent(s);
              },
              icon: const EduFlowIcon(Icons.edit_outlined, size: 17),
              label: const Text('Edit Student'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _kvRow(String k, String v) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final glyph = switch (k) {
      'Email' => 'StudentEmail',
      'Roll Number' => 'Tag01',
      'Parent / Guardian' => 'UserGroup',
      'Parent Phone' => 'ParentPhone',
      'Status' => 'Shield02',
      _ => 'Info',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          EduFlowGlyph(
              name: glyph, size: 20, color: TierPalette.textSecondary(isDark)),
          const SizedBox(width: 8),
          Expanded(
              flex: 4,
              child: Text(k,
                  style: TextStyle(
                      fontSize: 12.5,
                      color: TierPalette.textSecondary(isDark)))),
          const SizedBox(width: 10),
          Expanded(
              flex: 6,
              child: Text(v,
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w600),
                  textAlign: TextAlign.end)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('students.manage');
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final instType = auth.org?.institutionType;

    final classWingMap = <int, AcademicWing>{};
    for (final c in _classes) {
      if (c is! Map) continue;
      final cid = HierarchyAdapter.asInt(c['id']);
      if (cid != null) {
        classWingMap[cid] = HierarchyAdapter.classifyClassWing(
          Map<String, dynamic>.from(c),
          institutionType: instType,
        );
      }
    }

    final filteredStudents = _students.where((raw) {
      if (raw is! Map) return false;
      if (_selectedWing == AcademicWing.general) return true;
      final cid = HierarchyAdapter.asInt(raw['class_id']);
      final w = (cid != null ? classWingMap[cid] : null) ??
          HierarchyAdapter.classifyClassWing(
            {'name': raw['class_name'] ?? ''},
            institutionType: instType,
          );
      return w == _selectedWing;
    }).toList();

    final page = _page.clamp(
        0,
        filteredStudents.isEmpty
            ? 0
            : (filteredStudents.length - 1) ~/ _pageSize);
    final visibleStudents =
        filteredStudents.skip(page * _pageSize).take(_pageSize).toList();
    return Scaffold(
      backgroundColor:
          isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      floatingActionButton: canManage
          ? EduFlowAdaptiveFab(
              onPressed: _showAdmitDialog,
              icon: const EduFlowIcon(Icons.add),
              label: const Text('Add student'),
            )
          : null,
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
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
                onRetry: _loadData,
                requiresSignIn: _requiresSignIn,
              ),
              const SizedBox(height: 12),
            ],
            Row(children: [
              Expanded(
                  child: RoundedExpandableSearch(
                      hintText: 'Search students…',
                      initiallyExpanded: true,
                      onChanged: _onSearch,
                      tooltip: 'Search students')),
              if (canManage) ...[
                const SizedBox(width: 8),
                SizedBox(
                    width: 48,
                    height: 48,
                    child: IconButton.filledTonal(
                        key: const ValueKey('student-csv-import'),
                        tooltip: 'Import CSV',
                        onPressed: _showBulkImportDialog,
                        icon: const EduFlowIcon(Icons.upload_file_rounded,
                            size: 22),
                        style:
                            IconButton.styleFrom(shape: const CircleBorder())))
              ],
            ]),
            const SizedBox(height: 10),
            if (_classes.isNotEmpty)
              Row(children: [
                Expanded(
                    child: PopupMenuButton<AcademicWing>(
                        key: const ValueKey('student-wing-filter'),
                        tooltip: 'Filter by wing',
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                        initialValue: _selectedWing,
                        onSelected: (w) {
                          final reset = _selectedClassId != null &&
                              w != AcademicWing.general &&
                              classWingMap[_selectedClassId] != w;
                          setState(() {
                            _selectedWing = w;
                            _page = 0;
                            if (reset) _selectedClassId = null;
                          });
                          if (reset) _loadData();
                        },
                        itemBuilder: (_) => [
                              for (final wing in [
                                AcademicWing.general,
                                ...AcademicWing.operationalWings
                              ])
                                PopupMenuItem(
                                    value: wing, child: Text(wing.shortLabel))
                            ],
                        child: _filterControl(Icons.tune_rounded,
                            'Wing: ${_selectedWing.shortLabel}'))),
                const SizedBox(width: 8),
                Expanded(
                    child: PopupMenuButton<String>(
                        key: const ValueKey('student-class-filter'),
                        tooltip: 'Filter by class',
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                        initialValue: _selectedClassId?.toString() ?? 'all',
                        onSelected: (value) {
                          setState(() {
                            _selectedClassId =
                                value == 'all' ? null : int.tryParse(value);
                            _page = 0;
                          });
                          _loadData();
                        },
                        itemBuilder: (_) => [
                              const PopupMenuItem(
                                  value: 'all', child: Text('All classes')),
                              for (final c
                                  in _classes.whereType<Map>().where((c) {
                                final id = HierarchyAdapter.asInt(c['id']);
                                return id != null &&
                                    (_selectedWing == AcademicWing.general ||
                                        classWingMap[id] == _selectedWing);
                              }))
                                PopupMenuItem(
                                    value: HierarchyAdapter.asInt(c['id'])
                                        .toString(),
                                    child:
                                        Text((c['name'] ?? 'Class').toString()))
                            ],
                        child: _filterControl(
                            Icons.school_outlined,
                            _selectedClassId == null
                                ? 'All classes'
                                : (_classes.whereType<Map>().firstWhere(
                                            (c) =>
                                                HierarchyAdapter.asInt(
                                                    c['id']) ==
                                                _selectedClassId,
                                            orElse: () =>
                                                {'name': 'Class'})['name'] ??
                                        'Class')
                                    .toString()))),
              ]),
            const SizedBox(height: 16),
            Expanded(
              child: filteredStudents.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          EduFlowIcon(Icons.school_outlined,
                              size: 48,
                              color: TierPalette.textSecondary(isDark)),
                          const SizedBox(height: 12),
                          Text(
                            _error == null
                                ? 'No students found.'
                                : 'Student records unavailable.',
                            style: TextStyle(
                                color: TierPalette.textSecondary(isDark)),
                          ),
                        ],
                      ),
                    )
                  : EduFlowThinScrollbar(
                      builder: (context, controller) => ListView.separated(
                            controller: controller,
                            primary: false,
                            padding: EdgeInsets.only(
                                bottom: AppShell.floatingFabPadding(context,
                                    hasFab: canManage)),
                            physics: const BouncingScrollPhysics(),
                            itemCount: visibleStudents.length +
                                (filteredStudents.length > 10 ? 1 : 0),
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, i) {
                              if (i == visibleStudents.length)
                                return EduFlowPaginator(
                                  totalItems: filteredStudents.length,
                                  page: page,
                                  pageSize: _pageSize,
                                  onPageChanged: (value) =>
                                      setState(() => _page = value),
                                  onPageSizeChanged: (value) => setState(() {
                                    _pageSize = value;
                                    _page = 0;
                                  }),
                                );
                              final s = Map<String, dynamic>.from(
                                  visibleStudents[i] as Map);
                              final name =
                                  (s['full_name'] ?? 'Student').toString();
                              final className =
                                  s['class_name'] ?? 'Class not assigned';
                              final roll = s['roll_number']?.toString();
                              final status =
                                  (s['status'] ?? '').toString().toLowerCase();
                              final enrollmentStatus =
                                  status.isNotEmpty && status != 'active'
                                      ? status[0].toUpperCase() +
                                          status.substring(1)
                                      : null;

                              const iconColors = [
                                Color(0xFF2563D8),
                                Color(0xFF10B981),
                                Color(0xFFF59E0B),
                                Color(0xFF0284C7),
                                Color(0xFFEC4899),
                              ];
                              final accentColor =
                                  iconColors[i % iconColors.length];

                              final sid = HierarchyAdapter.asInt(s['id']);
                              return RecordFeedbackMotion(
                                  key: ValueKey(sid ?? 'student-row-$i'),
                                  shineRevision: _shine[sid] ?? 0,
                                  removing: _removing.contains(sid),
                                  child: EduFlowCard(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 12),
                                    onTap: sid == null
                                        ? () =>
                                            _openStudent360Sheet(s, canManage)
                                        : () => _openStudentRecord(
                                            sid, name, canManage),
                                    child: Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 20,
                                          backgroundColor: TierPalette.softTint(
                                              accentColor, isDark),
                                          child: Text(
                                            name.isNotEmpty ? name[0] : 'S',
                                            style: TextStyle(
                                              color: accentColor,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 15,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                name,
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14,
                                                  color:
                                                      TierPalette.textPrimary(
                                                          isDark),
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                roll != null && roll.isNotEmpty
                                                    ? '$className • Roll $roll'
                                                    : className,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color:
                                                      TierPalette.textSecondary(
                                                          isDark),
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                              if (enrollmentStatus != null)
                                                Text(enrollmentStatus,
                                                    style: Theme.of(context)
                                                        .textTheme
                                                        .labelSmall
                                                        ?.copyWith(
                                                            color: Theme.of(
                                                                    context)
                                                                .colorScheme
                                                                .onSurfaceVariant)),
                                            ],
                                          ),
                                        ),
                                        if (canManage && sid != null)
                                          PopupMenuButton<String>(
                                            tooltip:
                                                'Student actions for $name',
                                            icon: const EduFlowIcon(
                                                Icons.more_vert_rounded,
                                                size: 22),
                                            onSelected: (action) {
                                              if (action == 'edit')
                                                _editStudent(s);
                                              if (action == 'archive')
                                                _archiveStudent(s);
                                              if (action == 'enroll')
                                                _showAdmitDialog(
                                                    existingStudent: s);
                                            },
                                            itemBuilder: (_) => [
                                              const PopupMenuItem(
                                                  value: 'edit',
                                                  child: ListTile(
                                                      contentPadding:
                                                          EdgeInsets.zero,
                                                      leading: EduFlowIcon(
                                                          Icons.edit_outlined),
                                                      title: Text(
                                                          'Edit student'))),
                                              if (s['class_id'] == null)
                                                const PopupMenuItem(
                                                    value: 'enroll',
                                                    child: ListTile(
                                                        contentPadding:
                                                            EdgeInsets.zero,
                                                        leading: EduFlowIcon(Icons
                                                            .school_outlined),
                                                        title: Text('Enroll'))),
                                              if (status != 'archived')
                                                const PopupMenuItem(
                                                    value: 'archive',
                                                    child: ListTile(
                                                        contentPadding:
                                                            EdgeInsets.zero,
                                                        leading: EduFlowIcon(Icons
                                                            .archive_outlined),
                                                        title: Text(
                                                            'Delete / archive')))
                                            ],
                                          ),
                                        EduFlowIcon(Icons.chevron_right_rounded,
                                            size: 22,
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurfaceVariant),
                                      ],
                                    ),
                                  ));
                            },
                          )),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterControl(IconData icon, String label) =>
      EduFlowFilterFace(icon: icon, label: label);
}
