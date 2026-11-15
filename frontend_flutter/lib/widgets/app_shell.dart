import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/constants.dart';
import '../state/auth_provider.dart';

class NavDestinationItem {
  final String title;
  final IconData icon;
  final String permission;

  const NavDestinationItem({
    required this.title,
    required this.icon,
    required this.permission,
  });
}

class AppShell extends StatefulWidget {
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final Widget child;

  const AppShell({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.child,
  });

  /// Screens the phone bottom bar jumps to: Home, Students, Attendance, Homework.
  /// These are positions in the full screen list, not positions in the bar.
  static const List<int> bottomBarScreens = [0, 1, 5, 6];

  static const List<NavDestinationItem> destinations = [
    NavDestinationItem(title: 'Dashboard', icon: Icons.dashboard_outlined, permission: 'dashboard.view'),
    NavDestinationItem(title: 'Students', icon: Icons.school_outlined, permission: 'students.view'),
    NavDestinationItem(title: 'Faculty', icon: Icons.badge_outlined, permission: 'teachers.view'),
    NavDestinationItem(title: 'Classes', icon: Icons.meeting_room_outlined, permission: 'classes.view'),
    NavDestinationItem(title: 'Timetable', icon: Icons.calendar_month_outlined, permission: 'timetable.view'),
    NavDestinationItem(title: 'Attendance', icon: Icons.fact_check_outlined, permission: 'attendance.view'),
    NavDestinationItem(title: 'LMS Homework', icon: Icons.assignment_outlined, permission: 'assignments.view'),
    NavDestinationItem(title: 'Exams & Grades', icon: Icons.grade_outlined, permission: 'exams.view'),
    NavDestinationItem(title: 'Fees & Billing', icon: Icons.receipt_long_outlined, permission: 'fees.view'),
    NavDestinationItem(title: 'Library', icon: Icons.local_library_outlined, permission: 'library.view'),
    NavDestinationItem(title: 'Notice Board', icon: Icons.campaign_outlined, permission: 'notices.view'),
    NavDestinationItem(title: 'Campus Chat', icon: Icons.chat_bubble_outline, permission: 'chat.use'),
    NavDestinationItem(title: 'Settings', icon: Icons.settings_outlined, permission: 'settings.view'),
  ];

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  bool _isCollapsed = false;
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isDesktop = MediaQuery.of(context).size.width >= 900;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final visibleDestinations = AppShell.destinations
        .where((d) => auth.hasPermission(d.permission))
        .toList();

    if (isDesktop) {
      // Desktop / Tablet Landscape Layout
      return Scaffold(
        body: Row(
          children: [
            // Left Collapsible Sidebar Navigation
            Container(
              width: _isCollapsed ? 76 : 240,
              decoration: BoxDecoration(
                color: isDark ? AppConstants.darkSurface : Colors.white,
                border: Border(
                  right: BorderSide(
                    color: isDark ? AppConstants.darkBorder : AppConstants.lightBorder,
                  ),
                ),
              ),
              child: Column(
                children: [
                  // Logo header & Brand
                  Container(
                    height: 64,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    alignment: Alignment.centerLeft,
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [AppConstants.primaryIndigo, AppConstants.primaryDark],
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          alignment: Alignment.center,
                          child: const Text(
                            'E',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                            ),
                          ),
                        ),
                        if (!_isCollapsed) ...[
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  auth.org?.name ?? AppConstants.appName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 14,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                Text(
                                  auth.currentCampus?.name ?? 'Main Campus',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.grey.shade500,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  // Campus Switcher Dropdown (if multiple campuses exist)
                  if (!_isCollapsed && auth.campuses.length > 1)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: isDark ? Colors.black26 : Colors.grey.shade100,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<int>(
                            isExpanded: true,
                            value: auth.activeCampusId,
                            icon: const Icon(Icons.arrow_drop_down, size: 18),
                            items: auth.campuses.map((c) {
                              return DropdownMenuItem<int>(
                                value: c.id,
                                child: Text(
                                  c.name,
                                  style: const TextStyle(fontSize: 12),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              );
                            }).toList(),
                            onChanged: (id) {
                              if (id != null) auth.switchCampus(id);
                            },
                          ),
                        ),
                      ),
                    ),

                  const Divider(height: 1),

                  // Navigation Items List
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: visibleDestinations.length,
                      itemBuilder: (context, index) {
                        final item = visibleDestinations[index];
                        final originalIndex = AppShell.destinations.indexOf(item);
                        final isSelected = widget.selectedIndex == originalIndex;

                        return Container(
                          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          child: ListTile(
                            dense: true,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                            ),
                            selected: isSelected,
                            selectedTileColor: isDark
                                ? AppConstants.primaryIndigo.withOpacity(0.2)
                                : AppConstants.primaryLight,
                            selectedColor: AppConstants.primaryIndigo,
                            leading: Icon(
                              item.icon,
                              color: isSelected
                                  ? AppConstants.primaryIndigo
                                  : (isDark ? Colors.grey.shade400 : Colors.grey.shade700),
                              size: 20,
                            ),
                            title: _isCollapsed
                                ? null
                                : Text(
                                    item.title,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                                    ),
                                  ),
                            onTap: () => widget.onDestinationSelected(originalIndex),
                          ),
                        );
                      },
                    ),
                  ),

                  // Bottom Profile & Theme toggle
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      border: Border(
                        top: BorderSide(
                          color: isDark ? AppConstants.darkBorder : AppConstants.lightBorder,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 16,
                          backgroundColor: AppConstants.primaryIndigo,
                          child: Text(
                            auth.user?.fullName.isNotEmpty == true ? auth.user!.fullName[0] : 'U',
                            style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                          ),
                        ),
                        if (!_isCollapsed) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  auth.user?.fullName ?? 'User',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                                  overflow: TextOverflow.ellipsis,
                                ),
                                Text(
                                  auth.user?.roleName ?? 'Faculty',
                                  style: TextStyle(fontSize: 10, color: Colors.grey.shade500),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              auth.isDarkMode ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                              size: 18,
                            ),
                            onPressed: () => auth.toggleDarkMode(),
                            tooltip: 'Toggle Theme',
                          ),
                          IconButton(
                            icon: const Icon(Icons.logout_outlined, size: 18),
                            onPressed: () => auth.logout(),
                            tooltip: 'Logout',
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Main Content Area
            Expanded(child: widget.child),
          ],
        ),
      );
    } else {
      // Mobile / Compact Layout
      return Scaffold(
        key: _scaffoldKey,
        appBar: AppBar(
          title: Text(
            auth.org?.name ?? AppConstants.appName,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          actions: [
            IconButton(
              icon: Icon(auth.isDarkMode ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
              onPressed: () => auth.toggleDarkMode(),
            ),
            IconButton(
              icon: const Icon(Icons.logout_outlined),
              onPressed: () => auth.logout(),
            ),
          ],
        ),
        drawer: Drawer(
          child: Column(
            children: [
              UserAccountsDrawerHeader(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [AppConstants.primaryIndigo, AppConstants.primaryDark],
                  ),
                ),
                accountName: Text(auth.user?.fullName ?? 'User'),
                accountEmail: Text('${auth.user?.email} (${auth.user?.roleName})'),
                currentAccountPicture: CircleAvatar(
                  backgroundColor: Colors.white,
                  child: Text(
                    auth.user?.fullName.isNotEmpty == true ? auth.user!.fullName[0] : 'E',
                    style: const TextStyle(color: AppConstants.primaryIndigo, fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              Expanded(
                child: ListView.builder(
                  itemCount: visibleDestinations.length,
                  itemBuilder: (context, index) {
                    final item = visibleDestinations[index];
                    final originalIndex = AppShell.destinations.indexOf(item);
                    return ListTile(
                      leading: Icon(item.icon),
                      title: Text(item.title),
                      selected: widget.selectedIndex == originalIndex,
                      onTap: () {
                        Navigator.pop(context);
                        widget.onDestinationSelected(originalIndex);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        body: widget.child,
        bottomNavigationBar: NavigationBar(
          // Any screen that is not on the bar highlights "More".
          selectedIndex: AppShell.bottomBarScreens.contains(widget.selectedIndex)
              ? AppShell.bottomBarScreens.indexOf(widget.selectedIndex)
              : AppShell.bottomBarScreens.length,
          onDestinationSelected: (i) {
            if (i < AppShell.bottomBarScreens.length) {
              widget.onDestinationSelected(AppShell.bottomBarScreens[i]);
            } else {
              _scaffoldKey.currentState?.openDrawer();
            }
          },
          destinations: const [
            NavigationDestination(icon: Icon(Icons.dashboard_outlined), label: 'Home'),
            NavigationDestination(icon: Icon(Icons.school_outlined), label: 'Students'),
            NavigationDestination(icon: Icon(Icons.fact_check_outlined), label: 'Attendance'),
            NavigationDestination(icon: Icon(Icons.assignment_outlined), label: 'Homework'),
            NavigationDestination(icon: Icon(Icons.menu), label: 'More'),
          ],
        ),
      );
    }
  }
}
