import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/api_service.dart';
import '../core/constants.dart';
import '../state/auth_provider.dart';
import '../core/friendly_error.dart';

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

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  Future<void> _loadDashboard() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final res = await ApiService().get('/dashboard/overview');
      setState(() {
        _data = res;
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _error = friendlyError(e);
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.error_outline, size: 48, color: Colors.red),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Text(_error!, textAlign: TextAlign.center),
            ),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: _loadDashboard, child: const Text('Retry')),
          ],
        ),
      );
    }

    final kpis = _data?['kpis'] ?? {};
    final recentNotices = _data?['recent_notices'] as List<dynamic>? ?? [];
    final upcomingExams = _data?['upcoming_exams'] as List<dynamic>? ?? [];

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _loadDashboard,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Welcome Header
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 10,
                spacing: 12,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Welcome back, ${auth.user?.fullName ?? 'Faculty'} 👋',
                        style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${auth.org?.name} • ${auth.currentCampus?.name ?? 'Main Campus'}',
                        style: TextStyle(fontSize: 13, color: Colors.grey.shade500),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Theme.of(context).colorScheme.primary.withOpacity(0.3)),
                    ),
                    child: Text(
                      auth.user?.roleName.toUpperCase() ?? 'STAFF',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.bold,
                        fontSize: 11,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),

              // KPI Grid: school-wide totals are for staff. A student sees their own
              // quick links and notices instead of other people's counts.
              if (auth.user?.userType != 'student')
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  final crossAxisCount = width > 1100 ? 5 : (width > 700 ? 3 : 2);
                  return GridView.count(
                    crossAxisCount: crossAxisCount,
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    childAspectRatio: 1.5,
                    children: [
                      _kpiCard(
                        title: 'Total Students',
                        value: '${kpis['total_students'] ?? 0}',
                        icon: Icons.school_outlined,
                        color: Theme.of(context).colorScheme.primary,
                        subtitle: 'Active Enrollments',
                      ),
                      _kpiCard(
                        title: 'Faculty & Staff',
                        value: '${kpis['total_teachers'] ?? 0}',
                        icon: Icons.badge_outlined,
                        color: AppConstants.accentEmerald,
                        subtitle: 'Teaching Staff',
                      ),
                      _kpiCard(
                        title: 'Classes & Sections',
                        value: '${kpis['total_classes'] ?? 0}',
                        icon: Icons.meeting_room_outlined,
                        color: AppConstants.accentAmber,
                        subtitle: 'Active Batches',
                      ),
                      _kpiCard(
                        title: "Today's Attendance",
                        value: kpis['today_attendance_percent'] != null ? '${kpis['today_attendance_percent']}%' : '--',
                        icon: Icons.fact_check_outlined,
                        color: Colors.blue.shade700,
                        subtitle: 'Present Rate',
                      ),
                      if (auth.hasPermission('fees.view') && kpis['total_billed'] != null)
                      _kpiCard(
                        title: 'Fee Collection',
                        value: kpis['fee_collection_percent'] != null ? '${kpis['fee_collection_percent']}%' : '--',
                        icon: Icons.receipt_long_outlined,
                        color: Colors.purple.shade700,
                        subtitle: 'Term Realization',
                      ),
                    ],
                  );
                },
              ),
              if (auth.user?.userType != 'student') const SizedBox(height: 28),

              // Quick Actions
              const Text(
                'Quick Operations',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  if (auth.hasPermission('students.manage'))
                    _actionButton('Admit Student', Icons.person_add_alt_outlined, () => widget.onNavigate(1)),
                  if (auth.hasPermission('attendance.mark'))
                    _actionButton('Class Attendance', Icons.checklist_rtl_outlined, () => widget.onNavigate(5)),
                  if (auth.hasPermission('assignments.create'))
                    _actionButton('Assign Homework', Icons.add_task_outlined, () => widget.onNavigate(6)),
                  if (auth.hasPermission('timetable.view'))
                    _actionButton('View Timetable', Icons.calendar_today_outlined, () => widget.onNavigate(4)),
                  if (auth.hasPermission('fees.collect'))
                    _actionButton('Record Fees', Icons.payment_outlined, () => widget.onNavigate(8)),
                  if (auth.hasPermission('library.view'))
                    _actionButton('Library Catalog', Icons.menu_book_outlined, () => widget.onNavigate(9)),
                ],
              ),
              const SizedBox(height: 28),

              // Upcoming Exams & Notice Board
              Flex(
                direction: _narrow(context) ? Axis.vertical : Axis.horizontal,
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Upcoming Exams
                  _pane(
                    context,
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Upcoming Examinations',
                                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                                ),
                                TextButton(
                                  onPressed: () => widget.onNavigate(7),
                                  child: const Text('View All', style: TextStyle(fontSize: 12)),
                                ),
                              ],
                            ),
                            const Divider(height: 16),
                            if (upcomingExams.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 24),
                                child: Center(
                                  child: Text('No upcoming exams scheduled.', style: TextStyle(color: Colors.grey.shade500)),
                                ),
                              )
                            else
                              ListView.separated(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: upcomingExams.length,
                                separatorBuilder: (_, __) => const Divider(height: 12),
                                itemBuilder: (context, i) {
                                  final exam = upcomingExams[i];
                                  return ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    dense: true,
                                    leading: Container(
                                      padding: const EdgeInsets.all(8),
                                      decoration: BoxDecoration(
                                        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Icon(Icons.description_outlined, color: Theme.of(context).colorScheme.primary, size: 20),
                                    ),
                                    title: Text(exam['name'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                                    subtitle: Text('${exam['start_date']} to ${exam['end_date']}'),
                                    trailing: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.amber.shade100,
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        (exam['exam_type'] ?? 'Term').toUpperCase(),
                                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.amber.shade900),
                                      ),
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  _narrow(context) ? const SizedBox(height: 16) : const SizedBox(width: 16),

                  // Notice Board
                  _pane(
                    context,
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                const Text(
                                  'Campus Notice Board',
                                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                                ),
                                TextButton(
                                  onPressed: () => widget.onNavigate(10),
                                  child: const Text('View All', style: TextStyle(fontSize: 12)),
                                ),
                              ],
                            ),
                            const Divider(height: 16),
                            if (recentNotices.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 24),
                                child: Center(
                                  child: Text('No announcements yet.', style: TextStyle(color: Colors.grey.shade500)),
                                ),
                              )
                            else
                              ListView.separated(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: recentNotices.length,
                                separatorBuilder: (_, __) => const Divider(height: 12),
                                itemBuilder: (context, i) {
                                  final notice = recentNotices[i];
                                  final isUrgent = notice['priority'] == 'urgent';
                                  return ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    dense: true,
                                    leading: CircleAvatar(
                                      radius: 16,
                                      backgroundColor: isUrgent ? Colors.red.shade100 : Colors.indigo.shade50,
                                      child: Icon(
                                        isUrgent ? Icons.error_outline : Icons.notifications_none,
                                        color: isUrgent ? Colors.red.shade700 : Theme.of(context).colorScheme.primary,
                                        size: 18,
                                      ),
                                    ),
                                    title: Text(notice['title'] ?? '', style: const TextStyle(fontWeight: FontWeight.bold)),
                                    subtitle: Text(
                                      notice['content'] ?? '',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    trailing: Text(
                                      (notice['priority'] ?? 'normal').toUpperCase(),
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: isUrgent ? Colors.red.shade700 : Colors.grey.shade600,
                                      ),
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool _narrow(BuildContext context) => MediaQuery.of(context).size.width < 700;

  // Side by side on wide screens, stacked on phones.
  Widget _pane(BuildContext context, Widget child) =>
      _narrow(context) ? child : Expanded(child: child);

  Widget _kpiCard({
    required String title,
    required String value,
    required IconData icon,
    required Color color,
    required String subtitle,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(title, style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, color: color, size: 18),
                ),
              ],
            ),
            Text(
              value,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            Text(
              subtitle,
              style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
            ),
          ],
        ),
      ),
    );
  }

  Widget _actionButton(String title, IconData icon, VoidCallback onTap) {
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      onPressed: onTap,
      icon: Icon(icon, size: 18),
      label: Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
    );
  }
}
