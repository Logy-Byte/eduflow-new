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
import '../widgets/eduflow_illustrations.dart';
import '../widgets/eduflow_ui_components.dart';
import '../widgets/tier_architecture_widgets.dart';
import 'student_detail_screen.dart';

class DashboardScreen extends StatefulWidget {
  final ValueChanged<int> onNavigate;

  const DashboardScreen({super.key, required this.onNavigate});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  Map<String, dynamic>? _data;
  bool _isLoading = true;
  String? _error;
  bool _requiresSignIn = false;

  // Student / Faculty live timetable & LMS cockpit state
  List<dynamic> _studentAssignments = [];
  List<dynamic> _liveTimetable = [];
  List<dynamic> _linkedChildren = [];
  Map<String, dynamic>? _studentAttendanceSummary;

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  Future<void> _loadDashboard() async {
    setState(() {
      _isLoading = true;
      _error = null;
      _requiresSignIn = false;
    });
    try {
      final res = await ApiService().get('/dashboard/overview');
      if (!mounted) return;
      setState(() {
        _data = res is Map<String, dynamic> ? res : {};
        _isLoading = false;
      });
      _loadTierContextSilently();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e);
        _requiresSignIn = e is ApiException && e.statusCode == 401;
        _isLoading = false;
      });
    }
  }

  Future<void> _loadTierContextSilently() async {
    final auth = context.read<AuthProvider>();
    final userType = auth.user?.userType;

    if (userType == 'student' || userType == 'parent') {
      try {
        final results = await Future.wait<dynamic>([
          ApiService().get('/assignments').catchError((_) => const []),
          ApiService().get('/timetable').catchError((_) => const []),
          ApiService().get('/students').catchError((_) => const []),
        ]);
        if (!mounted) return;
        final kids = results[2] is List ? results[2] as List : [];
        Map<String, dynamic>? attSummary;
        if (kids.isNotEmpty && kids.first is Map) {
          final firstId = HierarchyAdapter.asInt((kids.first as Map)['id']);
          if (firstId != null) {
            final ov = await ApiService()
                .get('/students/$firstId/overview')
                .catchError((_) => null);
            if (ov is Map && ov['attendance'] is Map) {
              attSummary = {
                'attendance_rate_percent': ov['attendance']['rate_percent'],
              };
            }
          }
        }
        if (!mounted) return;
        setState(() {
          _studentAssignments = results[0] is List ? results[0] as List : [];
          _liveTimetable = results[1] is List ? results[1] as List : [];
          _linkedChildren = kids;
          _studentAttendanceSummary = attSummary;
        });
      } catch (_) {}
      return;
    }

    if (auth.isAuthenticated) {
      await HierarchyProvider.maybeOf(context, listen: false)?.refreshAll();
      if (!mounted) return;
      final slots =
          HierarchyProvider.maybeOf(context, listen: false)?.timetableSlots ??
              const [];
      if (slots.isNotEmpty) {
        setState(() => _liveTimetable = slots);
      }
    }
  }

  void _handleTierSelection(TierLevel tier, HierarchyProvider? hierarchy) {
    if (tier == TierLevel.campusLeadership) {
      hierarchy?.setActiveWingFilter(null);
    }
    widget.onNavigate(tier.destinationIndex);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final hierarchy = HierarchyProvider.maybeOf(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final kpis = _data?['kpis'] ?? {};
    final recentNotices = _data?['recent_notices'] as List<dynamic>? ?? [];
    final upcomingExams = _data?['upcoming_exams'] as List<dynamic>? ?? [];
    final userType = auth.user?.userType;
    final isStudentOrParent = userType == 'student' || userType == 'parent';

    final wingSummaries = hierarchy?.wingSummaries(
          institutionType: auth.org?.institutionType,
        ) ??
        HierarchyAdapter.buildWingSummaries(
          classes: const [],
          students: const [],
          faculty: const [],
          institutionType: auth.org?.institutionType,
        );
    final crossWingFaculty = hierarchy?.crossWingFaculty(
          institutionType: auth.org?.institutionType,
        ) ??
        const <FacultyCrossWingProfile>[];
    final crossWingFacultyCount =
        crossWingFaculty.where((f) => f.isCrossAdministrative).length;

    final activePeriodAlert = HierarchyAdapter.findActiveOrNextPeriod(
      _liveTimetable.isNotEmpty
          ? _liveTimetable
          : (hierarchy?.timetableSlots ?? const []),
    );

    return Scaffold(
      backgroundColor:
          isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      body: RefreshIndicator(
        onRefresh: () async {
          await _loadDashboard();
          if (mounted) {
            await HierarchyProvider.maybeOf(context, listen: false)
                ?.refreshAll(force: true);
          }
        },
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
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
                  onRetry: _loadDashboard,
                  requiresSignIn: _requiresSignIn,
                ),
                const SizedBox(height: 16),
              ],

              // Welcome Hero Banner Card
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xFF6C52FF),
                      Color(0xFF5038ED),
                      Color(0xFF3F26D8),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF5038ED).withValues(alpha: 0.35),
                      blurRadius: 20,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Welcome back,',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            auth.user?.fullName ?? 'Campus overview',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              letterSpacing: -0.5,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  auth.user?.roleName ?? 'School Management',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (auth.org != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    '${auth.org!.name} · ${auth.currentCampus?.name ?? 'Main Campus'}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    const SchoolBuildingIllustration(size: 96),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Tier 1-8 Architecture Rail + Live Explorer
              if (!isStudentOrParent) ...[
                TierArchitectureBanner(
                  activeTier: TierLevel.organization,
                  institutionType: auth.org?.institutionType,
                  organizationName: auth.org?.name,
                  classCount: hierarchy?.classes.length,
                  facultyCount: hierarchy?.teachers.length,
                  studentCount: hierarchy?.students.length,
                  crossWingCount: crossWingFacultyCount,
                  onTierSelected: (t) => _handleTierSelection(t, hierarchy),
                ),
                const SizedBox(height: 12),
                _buildInstitutionModelsStrip(auth, isDark),
                const SizedBox(height: 16),
              ],

              // Live Period Alert Banner (for both students & faculty when slots exist)
              if (activePeriodAlert != null) ...[
                LivePeriodAlertBanner(
                  alert: activePeriodAlert,
                  onTap: () => widget.onNavigate(4),
                ),
                const SizedBox(height: 16),
              ],

              // Role-Aware Student / Parent Cockpit (Tier 6)
              if (isStudentOrParent) ...[
                _buildStudentCockpit(
                  context: context,
                  isDark: isDark,
                  kpis: kpis,
                  upcomingExams: upcomingExams,
                ),
                const SizedBox(height: 20),
              ],

              // Admin / Staff KPI Bento Grid (Responsive maxCrossAxisExtent to prevent font-scale clipping)
              if (!isStudentOrParent && kpis['total_students'] != null) ...[
                GridView(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 280,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    mainAxisExtent: 138,
                  ),
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    BentoKpiTile(
                      icon: Icons.school_rounded,
                      iconColor: const Color(0xFF6B51FF),
                      value: '${kpis['total_students'] ?? '—'}',
                      label: 'Total Students',
                      badge: 'Tier 6',
                      onTap: () => widget.onNavigate(1),
                    ),
                    BentoKpiTile(
                      icon: Icons.badge_rounded,
                      iconColor: const Color(0xFF10B981),
                      value: '${kpis['total_teachers'] ?? '—'}',
                      label: 'Faculty & Staff',
                      badge: crossWingFacultyCount > 0
                          ? '$crossWingFacultyCount Cross-Wing'
                          : 'Tier 4',
                      onTap: () => widget.onNavigate(2),
                    ),
                    BentoKpiTile(
                      icon: Icons.meeting_room_rounded,
                      iconColor: const Color(0xFFF59E0B),
                      value: '${kpis['total_classes'] ?? '—'}',
                      label: "Today's & Sections",
                      badge: '3 Wings',
                      onTap: () => widget.onNavigate(3),
                    ),
                    if (auth.hasPermission('fees.view'))
                      BentoKpiTile(
                        icon: Icons.account_balance_wallet_rounded,
                        iconColor: const Color(0xFF0284C7),
                        value: kpis['total_billed'] != null
                            ? '${kpis['total_billed']}'
                            : '—',
                        label: 'Fee Collection',
                        badge: kpis['fee_collection_percent'] != null
                            ? '${kpis['fee_collection_percent']}%'
                            : 'Billing',
                        onTap: () => widget.onNavigate(8),
                      )
                    else
                      BentoKpiTile(
                        icon: Icons.fact_check_rounded,
                        iconColor: const Color(0xFF0284C7),
                        value: kpis['today_attendance_percent'] != null
                            ? '${kpis['today_attendance_percent']}%'
                            : '—',
                        label: "Today's Attendance",
                        badge: 'Live',
                        onTap: () => widget.onNavigate(5),
                      ),
                  ],
                ),
                const SizedBox(height: 22),
                if ((HierarchyAdapter.asInt(kpis['total_classes']) == 0) ||
                    (HierarchyAdapter.asInt(kpis['total_teachers']) == 0) ||
                    (HierarchyAdapter.asInt(kpis['total_students']) == 0)) ...[
                  _buildOnboardingChecklist(kpis, isDark),
                  const SizedBox(height: 20),
                ],
              ],

              // Tier 3 Campus Leadership — 3 Academic Wings
              if (!isStudentOrParent) ...[
                Text(
                  'Campus Leadership Wings',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: TierPalette.textPrimary(isDark),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Tier 3 Principal command across Primary, Secondary & College/Higher Ed',
                  style: TextStyle(
                    fontSize: 12,
                    color: TierPalette.textSecondary(isDark),
                  ),
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, constraints) {
                    if (constraints.maxWidth >= 860) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var i = 0; i < wingSummaries.length; i++) ...[
                            Expanded(
                              child: PrincipalWingCard(
                                summary: wingSummaries[i],
                                isSelected: hierarchy?.activeWingFilter ==
                                    wingSummaries[i].wing,
                                onTap: () {
                                  hierarchy?.setActiveWingFilter(
                                      wingSummaries[i].wing);
                                  widget.onNavigate(3);
                                },
                              ),
                            ),
                            if (i < wingSummaries.length - 1)
                              const SizedBox(width: 12),
                          ],
                        ],
                      );
                    }
                    return Column(
                      children: [
                        for (var i = 0; i < wingSummaries.length; i++) ...[
                          PrincipalWingCard(
                            summary: wingSummaries[i],
                            isSelected: hierarchy?.activeWingFilter ==
                                wingSummaries[i].wing,
                            onTap: () {
                              hierarchy
                                  ?.setActiveWingFilter(wingSummaries[i].wing);
                              widget.onNavigate(3);
                            },
                          ),
                          if (i < wingSummaries.length - 1)
                            const SizedBox(height: 10),
                        ],
                      ],
                    );
                  },
                ),
                const SizedBox(height: 24),
              ],

              // Quick Actions Section
              Text(
                'Quick Actions',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: TierPalette.textPrimary(isDark),
                ),
              ),
              const SizedBox(height: 14),

              GridView(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 175,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                  mainAxisExtent: 112,
                ),
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _quickActionCard(
                    label:
                        isStudentOrParent ? 'Student Profile' : 'Add Student',
                    icon: Icons.person_add_alt_1_rounded,
                    iconColor: const Color(0xFF6B51FF),
                    onTap: () => widget.onNavigate(1),
                  ),
                  _quickActionCard(
                    label: 'Class Attendance',
                    icon: Icons.fact_check_rounded,
                    iconColor: const Color(0xFF10B981),
                    onTap: () => widget.onNavigate(5),
                  ),
                  _quickActionCard(
                    label: 'Fee Estimates',
                    icon: Icons.receipt_long_rounded,
                    iconColor: const Color(0xFFF59E0B),
                    onTap: () => widget.onNavigate(8),
                  ),
                  _quickActionCard(
                    label: 'Exam',
                    icon: Icons.grade_rounded,
                    iconColor: const Color(0xFF0284C7),
                    onTap: () => widget.onNavigate(7),
                  ),
                  _quickActionCard(
                    label: 'Timetable',
                    icon: Icons.calendar_month_rounded,
                    iconColor: const Color(0xFF8B5CF6),
                    onTap: () => widget.onNavigate(4),
                  ),
                  _quickActionCard(
                    label: 'Notice Board',
                    icon: Icons.campaign_rounded,
                    iconColor: const Color(0xFFEC4899),
                    onTap: () => widget.onNavigate(10),
                  ),
                  if (!isStudentOrParent &&
                      (!auth.isAuthenticated ||
                          auth.hasPermission('teachers.view')))
                    _quickActionCard(
                      label: 'Staff Ops',
                      icon: Icons.engineering_rounded,
                      iconColor: TierPalette.staffIndigo,
                      onTap: () => widget.onNavigate(13),
                    ),
                  if (!auth.isAuthenticated ||
                      auth.hasPermission('students.view'))
                    _quickActionCard(
                      label: 'Student Services',
                      icon: Icons.card_membership_rounded,
                      iconColor: TierPalette.servicesRose,
                      onTap: () => widget.onNavigate(14),
                    ),
                  if (!isStudentOrParent &&
                      (!auth.isAuthenticated ||
                          auth.hasPermission('settings.manage')))
                    _quickActionCard(
                      label: 'Platform Admin',
                      icon: Icons.admin_panel_settings_rounded,
                      iconColor: TierPalette.platformCyan,
                      onTap: () => widget.onNavigate(15),
                    ),
                ],
              ),
              const SizedBox(height: 24),

              // Notice Board / Announcements Preview
              if (recentNotices.isNotEmpty) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Recent Notices',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: TierPalette.textPrimary(isDark),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => widget.onNavigate(10),
                      child: Text(
                        'View All  ›',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount:
                      recentNotices.length > 2 ? 2 : recentNotices.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final n = recentNotices[i];
                    return EduFlowCard(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: TierPalette.softTint(
                                  const Color(0xFF6B51FF), isDark),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.campaign_rounded,
                                color: Color(0xFF6B51FF), size: 22),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  n['title'] ?? '',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  n['content'] ?? '',
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: TierPalette.textSecondary(isDark)),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          EduFlowStatusBadge.event(
                              label: (n['priority'] ?? 'General')
                                  .toString()
                                  .toUpperCase()),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 20),
              ],

              // Upcoming Exams Preview
              if (upcomingExams.isNotEmpty) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Upcoming Exams',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: TierPalette.textPrimary(isDark),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => widget.onNavigate(7),
                      child: Text(
                        'View All  ›',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount:
                      upcomingExams.length > 2 ? 2 : upcomingExams.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (context, i) {
                    final exam = upcomingExams[i];
                    return EduFlowCard(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: TierPalette.softTint(
                                  const Color(0xFF0284C7), isDark),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.school_rounded,
                                color: Color(0xFF0284C7), size: 22),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  exam['name'] ?? '',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${exam['start_date']} - ${exam['end_date']}',
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: TierPalette.textSecondary(isDark)),
                                ),
                              ],
                            ),
                          ),
                          EduFlowStatusBadge.exam(
                              label: (exam['exam_type'] ?? 'Term')
                                  .toString()
                                  .toUpperCase()),
                        ],
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInstitutionModelsStrip(AuthProvider auth, bool isDark) {
    final currentType = (auth.org?.institutionType ?? 'k12_school').toLowerCase();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: TierPalette.institutionModels.map((model) {
          final isCurrent = (model.key == 'college' &&
                  (currentType == 'college' || currentType == 'university')) ||
              (model.key == 'coaching_center' &&
                  (currentType == 'coaching_center' ||
                      currentType == 'institute')) ||
              (model.key == currentType);
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: InkWell(
              onTap: () => widget.onNavigate(12),
              borderRadius: BorderRadius.circular(12),
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
                decoration: BoxDecoration(
                  color: isCurrent
                      ? TierPalette.softTint(model.accent, isDark)
                      : TierPalette.surfaceCard(isDark),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isCurrent
                        ? model.accent
                        : TierPalette.hairlineBorder(isDark),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(model.icon, size: 15, color: model.accent),
                    const SizedBox(width: 6),
                    Text(
                      '${model.title} · ${model.networkLabel}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight:
                            isCurrent ? FontWeight.w700 : FontWeight.w500,
                        color: TierPalette.textPrimary(isDark),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildStudentCockpit({
    required BuildContext context,
    required bool isDark,
    required dynamic kpis,
    required List<dynamic> upcomingExams,
  }) {
    final attRate = _studentAttendanceSummary?['attendance_rate_percent'] ??
        kpis['today_attendance_percent'];
    final todayIndex = (DateTime.now().weekday - 1).clamp(0, 5);
    final todaySlots = _liveTimetable
        .whereType<Map>()
        .where((s) => HierarchyAdapter.asInt(s['day_of_week']) == todayIndex)
        .toList();

    final auth = context.read<AuthProvider>();
    final isParent = auth.user?.userType == 'parent';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isParent) ...[
          Text(
            'My Children (${_linkedChildren.length})',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.bold,
              color: TierPalette.textPrimary(isDark),
            ),
          ),
          const SizedBox(height: 8),
          if (_linkedChildren.isEmpty)
            const EduFlowCard(
              child: Text(
                  'No children linked yet. Ask school admin to add your parent email on your child profile.'),
            )
          else
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: _linkedChildren.whereType<Map>().map((kid) {
                final kidId = HierarchyAdapter.asInt(kid['id']);
                return SizedBox(
                  width: 260,
                  child: EduFlowCard(
                    onTap: kidId == null
                        ? null
                        : () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => StudentDetailScreen(
                                  studentId: kidId,
                                  title: '${kid['full_name'] ?? 'Student'}',
                                ),
                              ),
                            ),
                    child: Row(
                      children: [
                        const CircleAvatar(child: Icon(Icons.school_rounded)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('${kid['full_name'] ?? ''}',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700)),
                              Text(
                                '${kid['class_name'] ?? 'Registered'}${kid['roll_number'] != null ? ' · Roll ${kid['roll_number']}' : ''}',
                                style: TextStyle(
                                    fontSize: 12,
                                    color: TierPalette.textSecondary(isDark)),
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          const SizedBox(height: 18),
        ],
        Text(
          isParent ? 'Parent Academic Cockpit' : 'Student Academic Cockpit',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: TierPalette.textPrimary(isDark),
          ),
        ),
        const SizedBox(height: 12),
        GridView(
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 260,
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            mainAxisExtent: 136,
          ),
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          children: [
            BentoKpiTile(
              icon: Icons.fact_check_rounded,
              iconColor: const Color(0xFF10B981),
              value: attRate != null ? '$attRate%' : '—',
              label: 'My Attendance Rate',
              badge: 'Daily',
              onTap: () => widget.onNavigate(5),
            ),
            BentoKpiTile(
              icon: Icons.auto_stories_rounded,
              iconColor: const Color(0xFF5B45E0),
              value: '${_studentAssignments.length}',
              label: 'Active Homework',
              badge: 'LMS',
              onTap: () => widget.onNavigate(6),
            ),
            BentoKpiTile(
              icon: Icons.workspace_premium_rounded,
              iconColor: const Color(0xFF0284C7),
              value: '${upcomingExams.length}',
              label: 'Exam Progress',
              badge: 'Report Cards',
              onTap: () => widget.onNavigate(7),
            ),
            BentoKpiTile(
              icon: Icons.schedule_rounded,
              iconColor: const Color(0xFFF59E0B),
              value: '${todaySlots.length}',
              label: 'Lectures Today',
              badge: 'Schedule',
              onTap: () => widget.onNavigate(4),
            ),
          ],
        ),
      ],
    );
  }

  Widget _quickActionCard({
    required String label,
    required IconData icon,
    required Color iconColor,
    required VoidCallback onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return EduFlowCard(
      padding: const EdgeInsets.all(8),
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: TierPalette.softTint(iconColor, isDark),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(icon, color: iconColor, size: 21),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: TierPalette.textPrimary(isDark),
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildOnboardingChecklist(Map<dynamic, dynamic> kpis, bool isDark) {
    final hasClasses = (HierarchyAdapter.asInt(kpis['total_classes']) ?? 0) > 0;
    final hasTeachers = (HierarchyAdapter.asInt(kpis['total_teachers']) ?? 0) > 0;
    final hasStudents = (HierarchyAdapter.asInt(kpis['total_students']) ?? 0) > 0;
    return EduFlowCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Quick Institution Setup Checklist',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
          ),
          const SizedBox(height: 8),
          _checkStep('1. Create Classes & Subjects', hasClasses,
              () => widget.onNavigate(3), isDark),
          _checkStep('2. Add Faculty / Lecturers', hasTeachers,
              () => widget.onNavigate(2), isDark),
          _checkStep('3. Add Students & Parent Contacts', hasStudents,
              () => widget.onNavigate(1), isDark),
          _checkStep('4. Schedule Timetable & Take Attendance', false,
              () => widget.onNavigate(4), isDark),
        ],
      ),
    );
  }

  Widget _checkStep(
      String title, bool done, VoidCallback onTap, bool isDark) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          children: [
            Icon(
              done ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
              size: 18,
              color: done
                  ? const Color(0xFF10B981)
                  : TierPalette.textSecondary(isDark),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  decoration: done ? TextDecoration.lineThrough : null,
                ),
              ),
            ),
            const Icon(Icons.arrow_forward_ios_rounded, size: 13),
          ],
        ),
      ),
    );
  }
}
