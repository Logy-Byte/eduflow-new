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
import '../widgets/faculty_edit_form.dart';
import '../widgets/faculty_form.dart';
import '../widgets/tier_architecture_widgets.dart';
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

  @override
  void initState() {
    super.initState();
    _loadTeachers();
  }

  Future<List<dynamic>> _safeGetList(String path) async {
    try {
      final res = await ApiService().get(path);
      return res is List ? res : const [];
    } catch (_) {
      return const [];
    }
  }

  Future<void> _loadTeachers() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait<List<dynamic>>([
        _safeGetList('/teachers'),
        _safeGetList('/classes'),
        _safeGetList('/subjects'),
        _safeGetList('/timetable'),
        _safeGetList('/timetable/workload'),
      ]);
      if (!mounted) return;
      setState(() {
        _teachers = results[0];
        _classes = results[1];
        _subjects = results[2];
        _timetableSlots = results[3];
        _workload = results[4];
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoading = false);
    }
  }

  Future<void> _addFaculty() async {
    final values = await showFacultyForm(context);
    if (values == null) return;
    try {
      await ApiService().post('/teachers', values);
      if (!mounted) return;
      EduFlowToast.showSuccess(context, 'Faculty added');
      await _loadTeachers();
      if (mounted) {
        await HierarchyProvider.maybeOf(context, listen: false)
            ?.refreshAll(force: true);
      }
    } catch (e) {
      if (!mounted) return;
      EduFlowToast.showError(context, friendlyError(e));
    }
  }

  Future<void> _editFaculty(Map<String, dynamic> t) async {
    final values = await showFacultyEditForm(context, teacher: t);
    if (values == null) return;
    try {
      await ApiService().put('/teachers/${t['id']}', values);
      if (!mounted) return;
      EduFlowToast.showSuccess(context, 'Faculty updated.');
      await _loadTeachers();
      if (mounted) {
        await HierarchyProvider.maybeOf(context, listen: false)
            ?.refreshAll(force: true);
      }
    } catch (e) {
      if (!mounted) return;
      EduFlowToast.showError(context, friendlyError(e));
    }
  }

  void _inspectLecturerSchedule(FacultyCrossWingProfile profile) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
    showEduFlowModal(
      context: context,
      builder: (ctx) => EduFlowFormSheet(
        title: profile.fullName,
        subtitle:
            '${profile.designation} • ${profile.departmentName} (${profile.employeeCode})',
        icon: Icons.hub_rounded,
        iconColor: profile.isCrossAdministrative
            ? TierPalette.facultyAmber
            : AppConstants.primaryIndigo,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                EduFlowStatusBadge(
                  label: profile.isCrossAdministrative
                      ? 'CROSS-WING LECTURER (${profile.wingsTaught.length} WINGS)'
                      : 'SINGLE-WING ASSIGNMENT',
                  backgroundColor: TierPalette.softTint(
                    profile.isCrossAdministrative
                        ? TierPalette.facultyAmber
                        : AppConstants.primaryIndigo,
                    isDark,
                  ),
                  textColor: profile.isCrossAdministrative
                      ? (isDark
                          ? const Color(0xFFFCD34D)
                          : const Color(0xFFB45309))
                      : (isDark
                          ? const Color(0xFFA5B4FC)
                          : const Color(0xFF4338CA)),
                ),
                EduFlowStatusBadge(
                  label:
                      '${profile.weeklyHoursScheduled.toStringAsFixed(1)} / ${profile.maxWeeklyHours.toStringAsFixed(0)} hrs/wk',
                  backgroundColor: TierPalette.pillSurface(isDark),
                  textColor: TierPalette.textPrimary(isDark),
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'Cross-Wing Class & Section Assignments',
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
            ),
            const SizedBox(height: 8),
            if (profile.assignments.isEmpty)
              Text(
                'No timetable slots or subjects mapped yet.',
                style: TextStyle(
                    fontSize: 12.5, color: TierPalette.textSecondary(isDark)),
              )
            else
              ...profile.assignments.map((a) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: a.wing.softBg(isDark),
                      borderRadius: BorderRadius.circular(12),
                      border:
                          Border.all(color: a.wing.color.withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        Icon(a.wing.icon, size: 18, color: a.wing.color),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${a.label} · ${a.subjectName}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w700, fontSize: 13),
                              ),
                              Text(
                                '${a.wing.principalTitle} (${a.wing.gradeBand})',
                                style: TextStyle(
                                    fontSize: 11, color: a.wing.color),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${a.periodsPerWeek}p/wk',
                          style: TierPalette.tabular(
                            TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                              color: a.wing.color,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )),
            if (profile.rawSlots.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Text(
                'Weekly Lecture Slots',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
              ),
              const SizedBox(height: 8),
              ...profile.rawSlots.take(8).map((slot) {
                final dayIdx = HierarchyAdapter.asInt(slot['day_of_week']) ?? 0;
                final dayStr =
                    (dayIdx >= 0 && dayIdx < days.length) ? days[dayIdx] : 'Day';
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 44,
                        child: Text(
                          dayStr,
                          style: const TextStyle(
                              fontWeight: FontWeight.w700, fontSize: 12),
                        ),
                      ),
                      Text(
                        '${slot['start_time']}–${slot['end_time']}',
                        style: TierPalette.tabular(
                          TextStyle(
                              fontSize: 12,
                              color: TierPalette.textSecondary(isDark)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          '${slot['subject_name'] ?? 'Lecture'} (${slot['room_number'] ?? 'Room'})',
                          style: const TextStyle(
                              fontSize: 12, fontWeight: FontWeight.w600),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final canManage = auth.hasPermission('teachers.manage');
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
    final avgUtil = profiles.isEmpty
        ? 0.0
        : profiles.fold<double>(0.0, (s, p) => s + p.utilizationPct) /
            profiles.length;

    final filteredProfiles = profiles
        .where((p) =>
            HierarchyAdapter.matchesDepartmentTrack(p, _selectedTrack))
        .toList();

    return Scaffold(
      backgroundColor:
          isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
      floatingActionButton: canManage
          ? FloatingActionButton.extended(
              onPressed: _addFaculty,
              icon: const Icon(Icons.add),
              label: const Text('Add faculty'),
            )
          : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Tier 4 Cross-Administrative Teaching Summary Header
                  if (_teachers.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: TierPalette.surfaceCard(isDark),
                        borderRadius: BorderRadius.circular(16),
                        border:
                            Border.all(color: TierPalette.hairlineBorder(isDark)),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: TierPalette.softTint(
                                  TierPalette.facultyAmber, isDark),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.hub_rounded,
                                color: TierPalette.facultyAmber, size: 20),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Tier 4 · Cross-Administrative Teaching',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 13.5,
                                    color: TierPalette.textPrimary(isDark),
                                  ),
                                ),
                                Text(
                                  'One lecturer can teach across multiple classes & sections managed by different principals (${profiles.length} total • $crossWingCount cross-wing • ${avgUtil.toStringAsFixed(0)}% avg load)',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: TierPalette.textSecondary(isDark),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    EduFlowFilterTabs<String>(
                      items: HierarchyAdapter.departmentTrackFilters,
                      selectedItem: _selectedTrack,
                      labelBuilder: (s) => s,
                      onSelected: (v) => setState(() => _selectedTrack = v),
                    ),
                    const SizedBox(height: 14),
                  ],

                  Expanded(
                    child: _teachers.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.badge_outlined,
                                    size: 48,
                                    color: TierPalette.textSecondary(isDark)),
                                const SizedBox(height: 12),
                                Text(
                                  canManage
                                      ? 'No faculty yet. Tap Add Faculty to create one.'
                                      : 'No faculty members listed.',
                                  style: TextStyle(
                                      color: TierPalette.textSecondary(isDark)),
                                ),
                              ],
                            ),
                          )
                        : filteredProfiles.isEmpty
                            ? Center(
                                child: Text(
                                  'No faculty match "$_selectedTrack".',
                                  style: TextStyle(
                                      color: TierPalette.textSecondary(isDark)),
                                ),
                              )
                            : RefreshIndicator(
                                onRefresh: _loadTeachers,
                                child: ListView.separated(
                                  physics:
                                      const AlwaysScrollableScrollPhysics(),
                                  itemCount: filteredProfiles.length,
                                  separatorBuilder: (_, __) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (context, i) {
                                    final profile = filteredProfiles[i];
                                    final rawTeacher = _teachers.firstWhere(
                                      (t) =>
                                          t is Map &&
                                          HierarchyAdapter.asInt(t['id']) ==
                                              profile.profileId,
                                      orElse: () => <String, dynamic>{},
                                    );
                                    return CrossWingLecturerCard(
                                      profile: profile,
                                      canEdit: canManage,
                                      onEdit: rawTeacher is Map &&
                                              rawTeacher.isNotEmpty
                                          ? () => _editFaculty(
                                                Map<String, dynamic>.from(
                                                    rawTeacher),
                                              )
                                          : null,
                                      onTap: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => TeacherDetailScreen(
                                            teacherId: profile.profileId,
                                            title: profile.fullName,
                                            canManage: canManage,
                                          ),
                                        ),
                                      ).then((_) => _loadTeachers()),
                                    );
                                  },
                                ),
                              ),
                  ),
                ],
              ),
            ),
    );
  }
}
