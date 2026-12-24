import '../core/responsive_layout.dart';
import '../widgets/eduflow_value_bar.dart';
import '../widgets/eduflow_pull_refresh.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/api_service.dart';
import '../core/friendly_error.dart';
import '../core/hierarchy_adapter.dart';
import '../core/tier_theme.dart';
import '../state/auth_provider.dart';
import '../state/hierarchy_provider.dart';
import '../widgets/api_error_notice.dart';
import '../widgets/app_shell.dart';
import '../widgets/dashboard_campus_environment.dart';
import '../widgets/dashboard_class_trend.dart';
import '../widgets/dashboard_network_explorer.dart';
import '../widgets/dashboard_scroll_reveal.dart';
import '../widgets/dashboard_quick_actions.dart';
import '../widgets/dashboard_visualizations.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/student_registration_wizard.dart';
import 'student_detail_screen.dart';

class DashboardScreen extends StatefulWidget {
  final ValueChanged<int> onNavigate;

  const DashboardScreen({super.key, required this.onNavigate});

  /// Preview/test harness override; normal app uses the device's local clock.
  @visibleForTesting
  static DateTime? previewEnvironmentTime;
  @visibleForTesting
  static DateTime? previewCalendarMonth;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map<String, dynamic>? _data;
  DateTime? _overviewLoadedAt;
  bool _isLoading = true;
  String? _error;
  bool _requiresSignIn = false;
  List<dynamic> _assignments = [];
  List<dynamic> _liveTimetable = [];
  List<dynamic> _linkedChildren = [];
  List<dynamic> _attendanceHistory = [];
  List<dynamic> _events = [];
  Map<String, dynamic>? _studentAttendanceSummary;
  int _loadGeneration = 0, _eventGeneration = 0;
  late DateTime _calendarMonth;
  bool _calendarLoading = false;
  bool? _tabActive;
  Timer? _reactivationTimer;
  Future<void>? _dashboardLoad;
  Object? _hierarchyProjectionKey;
  List<WingLeadershipSummary> _projectedWings = const [];
  int? _projectedCrossWingCount;

  @override
  void initState() {
    super.initState();
    _calendarMonth = DashboardScreen.previewCalendarMonth ?? DateTime.now();
    _loadDashboard();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = TickerMode.of(context);
    if (!active) {
      _reactivationTimer?.cancel();
    } else if (_tabActive == false) {
      // A retained Dashboard refreshes on return, but neither repaint nor
      // network-start work should compete with the moving navigation pill.
      _reactivationTimer?.cancel();
      _reactivationTimer = Timer(const Duration(milliseconds: 360), () {
        if (mounted && _tabActive == true) {
          unawaited(_loadDashboard(preserveSnapshot: _data != null));
        }
      });
    }
    _tabActive = active;
  }

  @override
  void dispose() {
    _reactivationTimer?.cancel();
    super.dispose();
  }

  Future<List<dynamic>> _list(String path,
      {Map<String, dynamic>? queryParams}) async {
    try {
      final result = await ApiService().get(path, queryParams: queryParams);
      return result is List ? result : [];
    } catch (_) {
      return [];
    }
  }

  bool _canVisit(AuthProvider auth, int index) =>
      !auth.isAuthenticated ||
      auth.hasPermission(AppShell.destinations[index].permission);

  void _navigate(int index) {
    if (_canVisit(context.read<AuthProvider>(), index)) {
      widget.onNavigate(index);
    }
  }

  Future<void> _loadDashboard(
      {bool preserveSnapshot = false, bool forceHierarchy = false}) {
    // Overlapping refreshes share the already-in-flight operation; generations
    // remain authoritative for separate calendar requests.
    if (_dashboardLoad != null) return _dashboardLoad!;
    final future = _performDashboardLoad(
        preserveSnapshot: preserveSnapshot, forceHierarchy: forceHierarchy);
    _dashboardLoad = future.whenComplete(() => _dashboardLoad = null);
    return _dashboardLoad!;
  }

  void _clearSnapshot() {
    _overviewLoadedAt = null;
    _data = null;
    _assignments = [];
    _liveTimetable = [];
    _linkedChildren = [];
    _attendanceHistory = [];
    _events = [];
    _calendarLoading = false;
    _studentAttendanceSummary = null;
  }

  Future<void> _performDashboardLoad(
      {required bool preserveSnapshot, required bool forceHierarchy}) async {
    final generation = ++_loadGeneration;
    setState(() {
      _isLoading = !preserveSnapshot;
      _error = null;
      _requiresSignIn = false;
      if (!preserveSnapshot) _clearSnapshot();
    });
    try {
      final res = await ApiService().get('/dashboard/overview');
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _data = res is Map<String, dynamic> ? res : {};
        _overviewLoadedAt = DateTime.now();
        _isLoading = false;
      });
      await _loadTierContextSilently(generation, preserveSnapshot,
          forceHierarchy: forceHierarchy);
    } catch (e) {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _error = friendlyError(e);
        _requiresSignIn = e is ApiException && e.statusCode == 401;
        if (_requiresSignIn) _clearSnapshot();
        _isLoading = false;
      });
    }
  }

  Future<void> _loadTierContextSilently(int generation, bool preserveSnapshot,
      {required bool forceHierarchy}) async {
    final auth = context.read<AuthProvider>();
    final userType = auth.user?.userType;
    final family = userType == 'student' || userType == 'parent';
    final hierarchy = HierarchyProvider.maybeOf(context, listen: false);

    // The assignments and timetable list routes are organization-scoped unless
    // filtered. Derive learner/parent class filters from linked students first.
    // Never request organization-wide records for a learner's visualization.
    if (family) {
      final kids = await _list('/students');
      if (!mounted || generation != _loadGeneration) return;
      final classes = kids
          .whereType<Map>()
          .map((kid) => HierarchyAdapter.asInt(kid['class_id']))
          .whereType<int>()
          .toSet();
      final assignments = <dynamic>[];
      final timetable = <dynamic>[];
      for (final classId in classes) {
        if (!mounted || generation != _loadGeneration) return;
        final results = await Future.wait<List<dynamic>>([
          if (_canVisit(auth, 6))
            _list('/assignments', queryParams: {'class_id': classId})
          else
            Future.value(<dynamic>[]),
          if (_canVisit(auth, 4))
            _list('/timetable', queryParams: {'class_id': classId})
          else
            Future.value(<dynamic>[]),
        ]);
        assignments.addAll(results[0]);
        timetable.addAll(results[1]);
      }
      Map<String, dynamic>? summary;
      List<dynamic> history = [];
      final child = kids.whereType<Map>().firstOrNull;
      final id = HierarchyAdapter.asInt(child?['id']);
      if (id != null) {
        try {
          final result = await ApiService().get('/students/$id/overview');
          if (result is Map && result['attendance'] is Map) {
            summary = {
              'attendance_rate_percent': result['attendance']['rate_percent']
            };
          }
        } catch (_) {}
        if (_canVisit(auth, 5)) {
          try {
            final now = DateTime.now();
            final fmt = DateFormat('yyyy-MM-dd');
            final result = await ApiService()
                .get('/attendance/student/$id/history', queryParams: {
              'start_date': fmt.format(now.subtract(const Duration(days: 27))),
              'end_date': fmt.format(now),
            });
            if (result is Map && result['records'] is List) {
              history = result['records'] as List;
            }
          } catch (_) {}
        }
      }
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _linkedChildren = kids;
        _assignments = assignments;
        _liveTimetable = timetable;
        _studentAttendanceSummary = summary;
        _attendanceHistory = history;
      });
    } else if (auth.isAuthenticated) {
      // The existing provider is the single source of campus-scoped records.
      await hierarchy?.refreshAll(force: forceHierarchy);
      if (!mounted || generation != _loadGeneration) return;
      // The backend teacher role receives the same org timetable by default.
      // Do not label those records as a teacher's schedule.
      final slots = hierarchy?.timetableSlots ?? const [];
      final assignments =
          _canVisit(auth, 6) ? await _list('/assignments') : <dynamic>[];
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _liveTimetable = slots;
        _assignments = assignments;
      });
    }
    if (!mounted || generation != _loadGeneration) return;
    await _loadCalendarMonth(_calendarMonth,
        preserveSnapshot: preserveSnapshot);
  }

  Future<void> _loadCalendarMonth(DateTime month,
      {bool preserveSnapshot = false}) async {
    if (!mounted) return;
    final auth = context.read<AuthProvider>();
    final request = ++_eventGeneration;
    final dashboard = _loadGeneration;
    setState(() {
      final sameMonth = _calendarMonth.year == month.year &&
          _calendarMonth.month == month.month;
      _calendarMonth = month;
      if (!preserveSnapshot || !sameMonth) _events = [];
      _calendarLoading = auth.isAuthenticated && _canVisit(auth, 19);
    });
    if (!_calendarLoading) return;
    final events = await _list('/events',
        queryParams: {'month': DateFormat('yyyy-MM').format(month)});
    if (!mounted || request != _eventGeneration || dashboard != _loadGeneration)
      return;
    setState(() {
      _calendarLoading = false;
      _events = events
          .whereType<Map>()
          .where((e) => e['is_published'] == true)
          .toList();
    });
  }

  void _selectTier(TierLevel tier, HierarchyProvider? hierarchy) {
    if (tier == TierLevel.campusLeadership) {
      hierarchy?.setActiveWingFilter(null);
    }
    _navigate(tier.destinationIndex);
  }

  bool _admissionOpen = false;
  Future<void> _openStudentAdmission() async {
    final auth = context.read<AuthProvider>();
    if (_admissionOpen || !auth.hasPermission('students.manage')) return;
    _admissionOpen = true;
    try {
      // Open the actual shared registration page on the first tap. Load the
      // permitted class options in parallel; no redirect through the directory.
      final hierarchy = HierarchyProvider.maybeOf(context, listen: false);
      final changed = await showStudentRegistrationWizard(context,
          classes: hierarchy?.classes ?? const [], loadClasses: () async {
        final result = await ApiService().get('/classes');
        if (result is! List) throw StateError('Class list unavailable');
        return result;
      });
      if (changed && mounted) {
        unawaited(_loadDashboard(
            preserveSnapshot: _data != null, forceHierarchy: true));
      }
    } finally {
      _admissionOpen = false;
    }
  }

  List<DashboardAction> _quickActions(AuthProvider auth, bool family) {
    final list = <DashboardAction>[];
    void add(String label, IconData icon, int route) {
      if (_canVisit(auth, route)) {
        list.add(DashboardAction(
            label: label, icon: icon, onTap: () => _navigate(route)));
      }
    }

    if (!family &&
        auth.hasPermission('students.manage') &&
        _canVisit(auth, 1)) {
      list.add(DashboardAction(
          label: 'Add Student',
          icon: Icons.person_add_alt_1_rounded,
          onTap: _openStudentAdmission));
    } else {
      add(family ? 'Student Profile' : 'Student Directory',
          Icons.people_alt_rounded, 1);
    }
    add('Class Attendance', Icons.fact_check_rounded, 5);
    add('Fee Estimates', Icons.receipt_long_rounded, 8);
    add('Exam', Icons.grade_rounded, 7);
    add('Timetable', Icons.calendar_month_rounded, 4);
    add('Notice Board', Icons.campaign_rounded, 10);
    if (!family) add('Staff Ops', Icons.engineering_rounded, 13);
    add('Student Services', Icons.card_membership_rounded, 14);
    if (!family) add('Platform Admin', Icons.admin_panel_settings_rounded, 15);
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final hierarchy = HierarchyProvider.maybeOf(context);
    final kpis =
        _data?['kpis'] is Map ? _data!['kpis'] as Map : <dynamic, dynamic>{};
    final notices = _data?['recent_notices'] is List
        ? _data!['recent_notices'] as List
        : <dynamic>[];
    final exams = _data?['upcoming_exams'] is List
        ? _data!['upcoming_exams'] as List
        : <dynamic>[];
    final type = auth.user?.userType;
    final family = type == 'student' || type == 'parent';
    final parent = type == 'parent';
    final roleTitle = type == 'student'
        ? 'Your Learning Dashboard'
        : parent
            ? 'Your Family Dashboard'
            : (type == 'teacher' || auth.user?.roleKey == 'teacher')
                ? 'Teaching Dashboard'
                : 'Your Campus Dashboard';

    // Provider refreshes replace the source lists. Cache this projection using
    // those identities so navigation/dependency rebuilds don't parse thousands
    // of records twice; a real changed snapshot still recomputes everything.
    if (!family && hierarchy != null) {
      final institutionType = auth.org?.institutionType;
      final key = (
        institutionType,
        hierarchy.classes,
        hierarchy.students,
        hierarchy.teachers,
        hierarchy.subjects,
        hierarchy.timetableSlots,
        hierarchy.workload,
        hierarchy.exams
      );
      if (key != _hierarchyProjectionKey) {
        _hierarchyProjectionKey = key;
        final faculty =
            hierarchy.crossWingFaculty(institutionType: institutionType);
        _projectedWings = HierarchyAdapter.buildWingSummaries(
            classes: hierarchy.classes,
            students: hierarchy.students,
            faculty: faculty,
            exams: hierarchy.exams,
            timetableSlots: hierarchy.timetableSlots,
            institutionType: institutionType);
        _projectedCrossWingCount =
            faculty.where((f) => f.isCrossAdministrative).length;
      }
    } else {
      _hierarchyProjectionKey = null;
      _projectedWings = const [];
      _projectedCrossWingCount = null;
    }
    final wings = _projectedWings;
    final crossWingCount = _projectedCrossWingCount;
    final firstChild = _linkedChildren.whereType<Map>().firstOrNull;
    final childName = firstChild?['full_name']?.toString();
    final scopedAttendance =
        _studentAttendanceSummary?['attendance_rate_percent'] ??
            (parent ? null : kpis['today_attendance_percent']);
    final actions = _quickActions(auth, family);
    final canShowClassTrend = !family &&
        auth.isAuthenticated &&
        auth.hasPermission('settings.manage') &&
        auth.hasPermission('attendance.view') &&
        auth.hasPermission('classes.view') &&
        auth.hasPermission('fees.view') &&
        auth.hasPermission('exams.view');
    final hasIncompleteSetup = !family &&
        ['total_students', 'total_teachers', 'total_classes']
            .any((key) => HierarchyAdapter.asInt(kpis[key]) == 0);
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      floatingActionButton:
          actions.isEmpty ? null : DashboardQuickActions(actions: actions),
      body: EduFlowPullRefresh(
        onRefresh: () async {
          // Show the existing snapshot during refresh and coalesce the one
          // hierarchy request. Avoid blanking/recreating the entire studio,
          // then immediately issuing the same eight API requests again.
          await _loadDashboard(
              preserveSnapshot: _data != null, forceHierarchy: true);
        },
        child: SingleChildScrollView(
          key: const PageStorageKey('dashboard-scroll'),
          physics: const BouncingScrollPhysics(
              parent: AlwaysScrollableScrollPhysics()),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DashboardCampusEnvironment(
                name: auth.user?.fullName ?? '',
                role: roleTitle,
                now: DashboardScreen.previewEnvironmentTime,
              ),
              Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: EduFlowResponsive.directoryMaxWidth),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                        MediaQuery.sizeOf(context).width < 360 ? 12 : 18,
                        18,
                        MediaQuery.sizeOf(context).width < 360 ? 12 : 18,
                        AppShell.floatingBarPadding(
                            context,
                            100 +
                                (actions.isEmpty
                                    ? 0
                                    : AppShell.floatingBarInset(context)))),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_isLoading)
                          const LinearProgressIndicator(minHeight: 2),
                        if (_error != null) ...[
                          ApiErrorNotice(
                              message: _error!,
                              onRetry: _loadDashboard,
                              requiresSignIn: _requiresSignIn),
                          const SizedBox(height: 12),
                        ],
                        if (parent) ...[
                          _linkedStudentProfiles(context),
                          const SizedBox(height: 16),
                        ],
                        if (!_isLoading && _data != null) ...[
                          DashboardDataStudio(
                            kpis: family ? const {} : kpis,
                            wings: wings,
                            students: family
                                ? const []
                                : hierarchy?.students ?? const [],
                            timetable: _liveTimetable.isNotEmpty || family
                                ? _liveTimetable
                                : hierarchy?.timetableSlots ?? const [],
                            assignments: _assignments,
                            notices: notices,
                            exams: exams,
                            attendanceHistory: _attendanceHistory,
                            events: _events,
                            showFees:
                                !family && auth.hasPermission('fees.view'),
                            studentScope: family,
                            attendance: family
                                ? dashboardPercent(scopedAttendance)
                                : dashboardPercent(
                                    kpis['today_attendance_percent']),
                            rateLabel: parent
                                ? childName == null
                                    ? 'Child Attendance Rate'
                                    : '$childName · recorded rate'
                                : family
                                    ? 'My Attendance Rate'
                                    : null,
                            onWingSelected: (wing) {
                              hierarchy?.setActiveWingFilter(wing);
                              _navigate(3);
                            },
                            onNavigate: _navigate,
                            loadedAt: _overviewLoadedAt,
                            calendarMonth: _calendarMonth,
                            calendarLoading: _calendarLoading,
                            onCalendarMonthChanged: _loadCalendarMonth,
                          ),
                          if (canShowClassTrend &&
                              (hierarchy?.classes.isNotEmpty ?? false)) ...[
                            const SizedBox(height: 20),
                            DashboardScrollReveal(
                                child: DashboardClassTrend(
                                    classes: hierarchy!.classes)),
                          ],
                        ],
                        if (hasIncompleteSetup) ...[
                          const SizedBox(height: 20),
                          _setupProgress(kpis),
                        ],
                        if (!family) ...[
                          const SizedBox(height: 22),
                          DashboardScrollReveal(
                              child: DashboardNetworkExplorer(
                            activeTier: TierLevel.organization,
                            canSelect: (tier) =>
                                _canVisit(auth, tier.destinationIndex),
                            onTierSelected: (tier) =>
                                _selectTier(tier, hierarchy),
                            organizationName: auth.org?.name,
                            institutionType: auth.org?.institutionType,
                            wings: wings,
                            activeWing: hierarchy?.activeWingFilter,
                            facultyCount: hierarchy?.teachers.length,
                            studentCount: hierarchy?.students.length,
                            classCount: hierarchy?.classes.length,
                            crossWingCount: crossWingCount,
                            onWingSelected: (wing) {
                              if (!_canVisit(auth, 3)) return;
                              hierarchy?.setActiveWingFilter(wing);
                              _navigate(3);
                            },
                            onInstitutionSelected: () => _navigate(12),
                          )),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _linkedStudentProfiles(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final children = _linkedChildren.whereType<Map>().toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('My Children (${children.length})',
            style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (children.isEmpty)
          Text('No linked child', style: TextStyle(color: cs.onSurfaceVariant))
        else
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final child in children)
              ActionChip(
                avatar: EduFlowIcon(Icons.school_rounded,
                    color: cs.primary, size: 18),
                label: Text(
                    '${child['full_name'] ?? 'Student'} · ${child['class_name'] ?? 'Registered'}'),
                onPressed: HierarchyAdapter.asInt(child['id']) == null
                    ? null
                    : () {
                        Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (_) => StudentDetailScreen(
                                    studentId:
                                        HierarchyAdapter.asInt(child['id'])!,
                                    title:
                                        '${child['full_name'] ?? 'Student'}')));
                      },
              ),
          ]),
      ],
    );
  }

  Widget _setupProgress(Map<dynamic, dynamic> kpis) {
    final steps = [
      ('Classes & subjects', 3, 'total_classes'),
      ('Faculty', 2, 'total_teachers'),
      ('Students & parents', 1, 'total_students'),
    ];
    final complete = steps
        .where((s) => (HierarchyAdapter.asInt(kpis[s.$3]) ?? 0) > 0)
        .length;
    return EduFlowCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Campus setup', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Row(children: [
          EduFlowValueBar(
              value: complete,
              total: steps.length,
              label: 'Campus setup progress',
              size: 52),
          const SizedBox(width: 12),
          Expanded(child: Text('$complete of ${steps.length} steps complete')),
        ]),
        const SizedBox(height: 8),
        for (final s in steps)
          ListTile(
            leading: EduFlowIcon((HierarchyAdapter.asInt(kpis[s.$3]) ?? 0) > 0
                ? Icons.check_circle_outline
                : Icons.circle_outlined),
            title: Text(s.$1),
            trailing: const EduFlowIcon(Icons.chevron_right_rounded),
            onTap: () => _navigate(s.$2),
          ),
        ListTile(
            leading: const EduFlowIcon(Icons.calendar_month_outlined),
            title: const Text('Schedule timetable & attendance'),
            trailing: const EduFlowIcon(Icons.chevron_right_rounded),
            onTap: () => _navigate(4)),
      ]),
    );
  }
}
