import 'package:eduflow_app/core/responsive_layout.dart';
import '../widgets/eduflow_module_scaffold.dart';
import '../widgets/eduflow_thin_scrollbar.dart';
import '../widgets/eduflow_record_title.dart';
import '../widgets/eduflow_pull_refresh.dart';
import 'package:eduflow_app/widgets/eduflow_scroll_fab.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import '../widgets/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
import '../core/friendly_error.dart';
import '../core/hierarchy_adapter.dart';
import '../state/auth_provider.dart';
import '../state/hierarchy_provider.dart';
import '../widgets/eduflow_form_sheet.dart';
import '../widgets/api_error_notice.dart';
import '../widgets/rounded_expandable_search.dart';
import '../widgets/record_feedback_motion.dart';
import '../widgets/eduflow_toast.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/faculty_edit_form.dart';
import '../widgets/faculty_form.dart';
import '../widgets/faculty_weekly_timetable.dart';
import '../widgets/eduflow_paginator.dart';
import '../widgets/faculty_bulk_import_sheet.dart';
import 'teacher_detail_screen.dart';

class TeachersScreen extends StatefulWidget {
  const TeachersScreen({super.key});

  @override
  State<TeachersScreen> createState() => _TeachersScreenState();
}

class _TeachersScreenState extends State<TeachersScreen> {
  List<dynamic> _teachers = [];
  List<dynamic> _classes = [];
  List<dynamic> _subjects = [];
  List<dynamic> _timetableSlots = [];
  List<dynamic> _workload = [];
  String _selectedTrack = 'All Faculty';
  bool _isLoading = true;
  bool _scheduleAvailable = false, _partialData = false;
  String? _error;
  String _query = '';
  final Map<int, int> _shineRevisions = {};
  final Set<int> _archiving = {}, _removing = {};
  int _loadSerial = 0;
  int _page = 0, _pageSize = 20;
  final _listScroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _loadTeachers();
  }

  @override
  void dispose() {
    _listScroll.dispose();
    super.dispose();
  }

  void _resetListScroll() {
    if (_listScroll.hasClients) _listScroll.jumpTo(0);
  }

  Future<List<dynamic>?> _safeGetList(String path) async {
    try {
      final res = await ApiService().get(path);
      return res is List ? res : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadTeachers() async {
    final serial = ++_loadSerial;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final teachers = await ApiService().get('/teachers');
      if (teachers is! List) throw StateError('Faculty records unavailable');
      final results = await Future.wait<List<dynamic>?>([
        _safeGetList('/classes'),
        _safeGetList('/subjects'),
        _safeGetList('/timetable'),
        _safeGetList('/timetable/workload'),
      ]);
      if (!mounted || serial != _loadSerial) return;
      setState(() {
        _teachers = teachers;
        _classes = results[0] ?? [];
        _subjects = results[1] ?? [];
        _timetableSlots = results[2] ?? [];
        _workload = results[3] ?? [];
        _scheduleAvailable = results[2] != null;
        _partialData = results.any((r) => r == null);
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || serial != _loadSerial) return;
      setState(() {
        _error = friendlyError(e);
        _isLoading = false;
      });
    }
  }

  Object _scope(AuthProvider auth) =>
      (auth.user?.id, auth.org?.id, auth.slug, auth.activeCampusId);
  bool _sameScope(Object scope) {
    if (!mounted) return false;
    final auth = context.read<AuthProvider>();
    return auth.hasPermission('teachers.manage') && _scope(auth) == scope;
  }

  void _checkScope(Object scope) {
    if (!_sameScope(scope))
      throw StateError(
          'Faculty permissions or campus changed. Open the form again.');
  }

  Future<void> _addFaculty() async {
    final auth = context.read<AuthProvider>();
    if (!auth.hasPermission('teachers.manage')) return;
    final scope = _scope(auth);
    final values = await showFacultyForm(context,
        references: FacultyReferenceChoices.load(_teachers),
        fallback: FacultyReferenceChoices.fromTeachers(_teachers),
        onSubmit: (values) async {
      _checkScope(scope);
      await ApiService().post('/teachers', values);
    });
    if (values == null || !_sameScope(scope)) return;
    EduFlowToast.showSuccess(context, 'Faculty added');
    await _loadTeachers();
    if (mounted)
      await HierarchyProvider.maybeOf(context, listen: false)
          ?.refreshAll(force: true);
  }

  Future<void> _editFaculty(Map<String, dynamic> t) async {
    final auth = context.read<AuthProvider>();
    if (!auth.hasPermission('teachers.manage')) return;
    final scope = _scope(auth);
    final id = HierarchyAdapter.asInt(t['id']);
    if (id == null) return;
    final values = await showFacultyEditForm(context,
        teacher: t,
        references: FacultyReferenceChoices.load(_teachers),
        fallback: FacultyReferenceChoices.fromTeachers(_teachers),
        onSubmit: (values) async {
      _checkScope(scope);
      await ApiService().put('/teachers/$id', values);
    });
    if (values == null || !_sameScope(scope)) return;
    EduFlowToast.showSuccess(context, 'Faculty updated.');
    await _loadTeachers();
    if (mounted) {
      setState(
          () => _shineRevisions.update(id, (r) => r + 1, ifAbsent: () => 1));
      await HierarchyProvider.maybeOf(context, listen: false)
          ?.refreshAll(force: true);
    }
  }

  Future<void> _importFaculty() async {
    final auth = context.read<AuthProvider>();
    if (!auth.hasPermission('teachers.manage')) return;
    final scope = _scope(auth);
    final count =
        await showFacultyBulkImport(context, onSubmit: (values) async {
      _checkScope(scope);
      await ApiService().post('/teachers', values);
    });
    if (!_sameScope(scope) || count == null) return;
    if (count > 0)
      EduFlowToast.showSuccess(context, '$count faculty record(s) created.');
    await _loadTeachers();
    if (mounted)
      await HierarchyProvider.maybeOf(context, listen: false)
          ?.refreshAll(force: true);
  }

  Future<void> _archiveFaculty(Map<String, dynamic> t) async {
    final auth = context.read<AuthProvider>();
    if (!auth.hasPermission('teachers.manage')) return;
    final scope = _scope(auth);
    final id = HierarchyAdapter.asInt(t['id']);
    if (id == null || !_archiving.add(id)) return;
    final name = (t['full_name'] ?? 'this faculty member').toString();
    try {
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('Archive faculty?'),
                  content: Text(
                      'Archive $name? Their login will be disabled, but attendance, timetable, payroll and other records are retained. Reassign any class teacher duties first.'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('Cancel')),
                    FilledButton(
                        style: FilledButton.styleFrom(
                            backgroundColor: Theme.of(ctx).colorScheme.error,
                            foregroundColor: Theme.of(ctx).colorScheme.onError),
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('Archive faculty')),
                  ]));
      if (confirmed != true || !_sameScope(scope)) return;
      final result = await ApiService().delete('/teachers/$id');
      if (!_sameScope(scope)) return;
      if (result is! Map || result['archived'] != true)
        throw StateError('Archive not confirmed');
      final delay = RecordFeedbackMotion.removalDelay(context);
      setState(() => _removing.add(id));
      await Future<void>.delayed(delay);
      if (!_sameScope(scope)) {
        if (mounted) setState(() => _removing.remove(id));
        return;
      }
      setState(() {
        _teachers = _teachers
            .where((t) => t is! Map || HierarchyAdapter.asInt(t['id']) != id)
            .toList();
        _removing.remove(id);
      });
      EduFlowToast.showSuccess(context, 'Faculty archived.');
      await _loadTeachers();
      if (mounted)
        await HierarchyProvider.maybeOf(context, listen: false)
            ?.refreshAll(force: true);
    } catch (e) {
      if (mounted) EduFlowToast.showError(context, friendlyError(e));
    } finally {
      _archiving.remove(id);
    }
  }

  Future<void> _openRecord(
      FacultyCrossWingProfile profile, bool canManage) async {
    if (profile.profileId <= 0) return;
    final reduced = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    final sign = Directionality.of(context) == TextDirection.rtl ? -1.0 : 1.0;
    var changedInDetail = false;
    final updated = await Navigator.push<bool>(
        context,
        PageRouteBuilder<bool>(
          transitionDuration: reduced ? Duration.zero : eduFlowIdentityForward,
          reverseTransitionDuration:
              reduced ? Duration.zero : eduFlowIdentityReverse,
          pageBuilder: (_, __, ___) => TeacherDetailScreen(
              teacherId: profile.profileId,
              title: profile.fullName,
              titleHeroTag: "faculty-title-${profile.profileId}",
              canManage: canManage,
              referenceTeachers: _teachers,
              onUpdated: () => changedInDetail = true),
          transitionsBuilder: (_, animation, __, child) => reduced
              ? child
              : SlideTransition(
                  position:
                      Tween<Offset>(begin: Offset(sign, 0), end: Offset.zero)
                          .chain(CurveTween(curve: Curves.easeInOutCubic))
                          .animate(animation),
                  child: child),
        ));
    if (mounted) {
      await _loadTeachers();
      if (mounted && (updated == true || changedInDetail))
        setState(() => _shineRevisions.update(profile.profileId, (r) => r + 1,
            ifAbsent: () => 1));
    }
  }

  Map<String, dynamic> _raw(FacultyCrossWingProfile profile) {
    final row = _teachers
        .whereType<Map>()
        .where((t) => HierarchyAdapter.asInt(t['id']) == profile.profileId);
    return row.isEmpty ? {} : Map<String, dynamic>.from(row.first);
  }

  Map? _work(FacultyCrossWingProfile profile) {
    final rows = _workload.whereType<Map>().where(
        (w) => HierarchyAdapter.asInt(w['teacher_id']) == profile.userId);
    return rows.isEmpty ? null : rows.first;
  }

  double? _capacity(FacultyCrossWingProfile profile) {
    final value = _work(profile)?['max_weekly_hours'] ??
        _raw(profile)['max_weekly_hours'];
    final parsed = double.tryParse(value?.toString() ?? '');
    return parsed != null && parsed.isFinite && parsed > 0 ? parsed : null;
  }

  bool _hasHours(FacultyCrossWingProfile profile) =>
      _work(profile)?['weekly_hours_scheduled'] != null || _scheduleAvailable;
  double? _utilization(FacultyCrossWingProfile profile) {
    final reported =
        double.tryParse(_work(profile)?['utilization_pct']?.toString() ?? '');
    if (reported != null && reported.isFinite) return reported;
    final cap = _capacity(profile);
    if (cap == null || cap <= 0 || !_hasHours(profile)) return null;
    return 100 * profile.weeklyHoursScheduled / cap;
  }

  void _inspectLecturerSchedule(FacultyCrossWingProfile profile) {
    final raw = _raw(profile);
    final cs = Theme.of(context).colorScheme;
    showEduFlowModal(
        context: context,
        builder: (ctx) => EduFlowFormSheet(
              title: profile.fullName,
              subtitle: [
                raw['designation'],
                raw['department_name'],
                raw['employee_code']
              ].where((v) => v != null && v.toString().isNotEmpty).join(' · '),
              icon: Icons.calendar_month_outlined,
              iconColor: cs.primary,
              body: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      if (profile.isCrossAdministrative)
                        const EduFlowStatusBadge(label: 'CROSS-WING'),
                      EduFlowStatusBadge(
                          label: _hasHours(profile)
                              ? '${profile.weeklyHoursScheduled.toStringAsFixed(1)} / ${_capacity(profile)?.toStringAsFixed(0) ?? '—'} hrs/wk'
                              : 'Weekly hours unavailable'),
                    ]),
                    const SizedBox(height: 16),
                    const Text('Class & Section Assignments',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                    if (profile.assignments.isEmpty)
                      const Text('No timetable slots or subjects mapped yet.')
                    else
                      for (final a in profile.assignments)
                        Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: Row(children: [
                              EduFlowIcon(a.wing.icon,
                                  size: 18, color: cs.primary),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: Text('${a.label} · ${a.subjectName}',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600))),
                              const SizedBox(width: 8),
                              Text('${a.periodsPerWeek}p/wk',
                                  style: TextStyle(
                                      color: cs.onSurfaceVariant,
                                      fontSize: 12)),
                            ])),
                    const SizedBox(height: 12),
                    const Text('Weekly Lecture Slots',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                    if (profile.rawSlots.isEmpty)
                      const Text('No scheduled lectures.')
                    else
                      FacultyWeeklyTimetable(slots: profile.rawSlots),
                  ]),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Close'))
              ],
            ));
  }

  Widget _facultyCard(FacultyCrossWingProfile p, bool canManage) {
    final cs = Theme.of(context).colorScheme;
    final raw = _raw(p);
    final details = [
      raw['designation'],
      raw['department_name'],
      raw['employee_code']
    ].where((v) => v != null && v.toString().trim().isNotEmpty).join(' · ');
    final avatarColors = <Color>[
      cs.primary,
      const Color(0xFF087E8B),
      const Color(0xFF6D5DAB),
      const Color(0xFFB45309),
      const Color(0xFFBE457C)
    ];
    final avatarColor = avatarColors[p.profileId.abs() % avatarColors.length];
    final initials = p.fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part.characters.first.toUpperCase())
        .join();
    return RecordFeedbackMotion(
      key: ValueKey('faculty-${p.profileId}'),
      shineRevision: _shineRevisions[p.profileId] ?? 0,
      removing: _removing.contains(p.profileId),
      child: EduFlowCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onTap: () => _openRecord(p, canManage),
        child: Row(children: [
          CircleAvatar(
              radius: 20,
              backgroundColor: avatarColor.withValues(alpha: .15),
              foregroundColor: Theme.of(context).brightness == Brightness.dark
                  ? cs.onSurface
                  : avatarColor,
              child: Text(initials,
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 14))),
          const SizedBox(width: 10),
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                EduFlowRecordTitle(
                    title: p.fullName,
                    tag: p.profileId <= 0
                        ? null
                        : "faculty-title-${p.profileId}",
                    maxLines: 2,
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall!
                        .copyWith(fontWeight: FontWeight.w800)),
                if (details.isNotEmpty)
                  Text(details,
                      style:
                          TextStyle(color: cs.onSurfaceVariant, fontSize: 12),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis),
                if (p.isCrossAdministrative || raw['is_active'] == false)
                  Wrap(spacing: 8, children: [
                    if (p.isCrossAdministrative)
                      Text('CROSS-WING',
                          style: TextStyle(
                              color: cs.primary,
                              fontSize: 10,
                              fontWeight: FontWeight.w800)),
                    if (raw['is_active'] == false)
                      Text('Inactive',
                          style: TextStyle(
                              color: cs.onSurfaceVariant, fontSize: 11)),
                  ]),
              ])),
          PopupMenuButton<String>(
            tooltip: 'Faculty actions for ${p.fullName}',
            icon: const EduFlowIcon(Icons.more_vert_rounded, size: 22),
            onSelected: (action) {
              if (action == 'edit' && canManage && raw.isNotEmpty)
                _editFaculty(raw);
              if (action == 'schedule') _inspectLecturerSchedule(p);
              if (action == 'archive' && canManage) _archiveFaculty(raw);
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                  value: 'schedule',
                  child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: EduFlowIcon(Icons.calendar_month_outlined),
                      title: Text('Weekly schedule'))),
              if (canManage && raw.isNotEmpty && p.profileId > 0)
                const PopupMenuItem(
                    value: 'edit',
                    child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: EduFlowIcon(Icons.edit_outlined),
                        title: Text('Edit faculty'))),
              if (canManage &&
                  raw.isNotEmpty &&
                  p.profileId > 0 &&
                  raw['is_active'] != false)
                const PopupMenuItem(
                    value: 'archive',
                    child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: EduFlowIcon(Icons.archive_outlined),
                        title: Text('Delete / archive'))),
            ],
          ),
          EduFlowIcon(Icons.chevron_right_rounded,
              color: cs.onSurfaceVariant, size: 22),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('teachers.manage');
    final cs = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final profiles = HierarchyAdapter.buildCrossWingFaculty(
      teachers: _teachers,
      classes: _classes,
      subjects: _subjects,
      timetableSlots: _timetableSlots,
      workload: _workload,
      institutionType: auth.org?.institutionType,
    );
    final crossWingCount =
        profiles.where((p) => p.isCrossAdministrative).length;
    final loads = profiles.map(_utilization).whereType<double>().toList();
    final average =
        loads.isEmpty ? null : loads.reduce((a, b) => a + b) / loads.length;
    final filtered = profiles.where((p) {
      if (!HierarchyAdapter.matchesDepartmentTrack(p, _selectedTrack))
        return false;
      if (_query.isEmpty) return true;
      final raw = _raw(p);
      return [
        p.fullName,
        for (final key in [
          'employee_code',
          'designation',
          'department_name',
          'email',
          'phone',
          'qualification',
          'specialization'
        ])
          raw[key],
        ...p.subjectNames,
        ...p.assignments.map((a) => a.label)
      ].any((v) => v.toString().toLowerCase().contains(_query));
    }).toList();
    final lastPage = filtered.isEmpty ? 0 : (filtered.length - 1) ~/ _pageSize;
    final page = _page.clamp(0, lastPage).toInt();
    final pageItems = filtered.skip(page * _pageSize).take(_pageSize).toList();
    Widget paginator() => EduFlowPaginator(
        totalItems: filtered.length,
        page: page,
        pageSize: _pageSize,
        scrollToStart: false,
        onPageChanged: (next) {
          _resetListScroll();
          setState(() => _page = next);
        },
        onPageSizeChanged: (size) {
          _resetListScroll();
          setState(() {
            _pageSize = size;
            _page = 0;
          });
        });
    return Scaffold(
      backgroundColor:
          isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      floatingActionButtonLocation: const EduFlowBoundedFabLocation(1120),
      floatingActionButton: canManage
          ? EduFlowAdaptiveFab(
              onPressed: _addFaculty,
              icon: const EduFlowIcon(Icons.add),
              label: const Text('Add faculty'))
          : null,
      body: EduFlowPullRefresh(
        onRefresh: _loadTeachers,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: EduFlowResponsive.directoryMaxWidth),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                  16,
                  12,
                  16,
                  16 +
                      AppShell.tabletFabViewportClearance(context,
                          hasFab: canManage)),
              child: LayoutBuilder(builder: (context, bodyBounds) {
                final labelledCsv = EduFlowResponsive.fitsInline(
                    bodyBounds.maxWidth,
                    MediaQuery.textScalerOf(context).scale(14),
                    minimumWidth: EduFlowResponsive.labeledToolbarBreakpoint);
                final inlineFilter = labelledCsv && bodyBounds.maxWidth >= 760;
                Widget trackFilter() => EduFlowFilterMenu<String>(
                    prefix: 'Track',
                    items: HierarchyAdapter.departmentTrackFilters,
                    selectedItem: _selectedTrack,
                    labelBuilder: (s) => s,
                    onSelected: (v) {
                      _resetListScroll();
                      setState(() {
                        _selectedTrack = v;
                        _page = 0;
                      });
                    });
                return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_isLoading) ...[
                        const LinearProgressIndicator(minHeight: 2),
                        const SizedBox(height: 8)
                      ],
                      if (_error != null) ...[
                        ApiErrorNotice(
                            message: _error!, onRetry: _loadTeachers),
                        const SizedBox(height: 8)
                      ],
                      Row(children: [
                        Expanded(
                            child: RoundedExpandableSearch(
                                hintText: 'Search faculty…',
                                tooltip: 'Search faculty',
                                initiallyExpanded: true,
                                onChanged: (value) {
                                  _resetListScroll();
                                  setState(() {
                                    _query = value.trim().toLowerCase();
                                    _page = 0;
                                  });
                                })),
                        if (inlineFilter && profiles.isNotEmpty) ...[
                          const SizedBox(width: 8),
                          ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 240),
                              child: trackFilter()),
                        ],
                        if (canManage) ...[
                          const SizedBox(width: 8),
                          if (labelledCsv)
                            Tooltip(
                                message: 'Import CSV',
                                child: FilledButton.tonalIcon(
                                    key: const ValueKey('faculty-csv-import'),
                                    onPressed: _importFaculty,
                                    style: FilledButton.styleFrom(
                                        minimumSize: const Size(0, 48)),
                                    icon: const EduFlowIcon(
                                        Icons.upload_file_rounded,
                                        size: 20),
                                    label: const Text('Import CSV')))
                          else
                            SizedBox(
                                width: 48,
                                height: 48,
                                child: IconButton.filledTonal(
                                    key: const ValueKey('faculty-csv-import'),
                                    tooltip: 'Import CSV',
                                    onPressed: _importFaculty,
                                    icon: const EduFlowIcon(
                                        Icons.upload_file_rounded,
                                        size: 22),
                                    style: IconButton.styleFrom(
                                        shape: const CircleBorder()))),
                        ]
                      ]),
                      const SizedBox(height: 10),
                      if (profiles.isNotEmpty) ...[
                        Text(
                            '${profiles.length} faculty · $crossWingCount cross-wing${average == null ? '' : ' · ${average.toStringAsFixed(0)}% average load'}',
                            style: TextStyle(
                                fontSize: 12, color: cs.onSurfaceVariant)),
                        if (_partialData)
                          Text('Some teaching records are unavailable.',
                              style: TextStyle(
                                  color: cs.onSurfaceVariant, fontSize: 12)),
                        if (!inlineFilter) ...[
                          const SizedBox(height: 10),
                          if (labelledCsv)
                            ConstrainedBox(
                                constraints:
                                    const BoxConstraints(maxWidth: 260),
                                child: trackFilter())
                          else
                            trackFilter(),
                        ],
                        const SizedBox(height: 12),
                      ],
                      Expanded(
                          child: filtered.isEmpty
                              ? ListView(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  children: [
                                      const SizedBox(height: 50),
                                      EduFlowIcon(Icons.badge_outlined,
                                          size: 48, color: cs.onSurfaceVariant),
                                      const SizedBox(height: 12),
                                      Text(
                                          _error != null
                                              ? 'Faculty records unavailable.'
                                              : _isLoading
                                                  ? 'Loading faculty…'
                                                  : profiles.isEmpty
                                                      ? (canManage
                                                          ? 'No faculty yet. Tap Add Faculty to create one.'
                                                          : 'No faculty members listed.')
                                                      : 'No faculty match your search or filter.',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                              color: cs.onSurfaceVariant)),
                                    ])
                              : EduFlowThinScrollbar(
                                  controller: _listScroll,
                                  builder: (context, controller) =>
                                      LayoutBuilder(
                                    builder: (context, bounds) {
                                      final columns =
                                          EduFlowResponsive.directoryColumns(
                                              bounds.maxWidth,
                                              MediaQuery.textScalerOf(context)
                                                  .scale(14),
                                              minimumCardWidth: 354,
                                              maxColumns: 2);
                                      final rowCount =
                                          (pageItems.length + columns - 1) ~/
                                              columns;
                                      return ListView.separated(
                                        controller: controller,
                                        primary: false,
                                        padding: EdgeInsets.only(
                                            bottom: AppShell
                                                        .tabletFabViewportClearance(
                                                            context,
                                                            hasFab: canManage) >
                                                    0
                                                ? 16
                                                : AppShell.floatingFabPadding(
                                                    context,
                                                    hasFab: canManage)),
                                        physics:
                                            const AlwaysScrollableScrollPhysics(),
                                        itemCount: rowCount + 1,
                                        separatorBuilder: (_, __) =>
                                            const SizedBox(height: 10),
                                        itemBuilder: (_, row) {
                                          if (row == rowCount)
                                            return paginator();
                                          if (columns == 1)
                                            return _facultyCard(
                                                pageItems[row], canManage);
                                          final first = row * columns;
                                          if (first + 1 == pageItems.length) {
                                            return Align(
                                              alignment: EduFlowResponsive
                                                      .centerDirectoryRow(row)
                                                  ? Alignment.center
                                                  : AlignmentDirectional
                                                      .centerStart,
                                              child: SizedBox(
                                                width: EduFlowResponsive
                                                    .directoryCardWidth(
                                                        bounds.maxWidth,
                                                        columns),
                                                child: _facultyCard(
                                                    pageItems[first],
                                                    canManage),
                                              ),
                                            );
                                          }
                                          return Row(
                                            key: ValueKey(
                                                'faculty-directory-row-$row'),
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Expanded(
                                                  child: _facultyCard(
                                                      pageItems[first],
                                                      canManage)),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                  child: first + 1 <
                                                          pageItems.length
                                                      ? _facultyCard(
                                                          pageItems[first + 1],
                                                          canManage)
                                                      : const SizedBox
                                                          .shrink()),
                                            ],
                                          );
                                        },
                                      );
                                    },
                                  ),
                                )),
                    ]);
              }),
            ),
          ),
        ),
      ),
    );
  }
}
