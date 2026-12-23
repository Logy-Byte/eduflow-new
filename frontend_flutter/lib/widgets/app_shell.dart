import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../core/constants.dart';
import '../state/auth_provider.dart';
import 'eduflow_logo.dart';
import 'change_password_form.dart';

class NavDestinationItem {
  final String title;
  final IconData icon;
  final String permission;
  final String section;

  const NavDestinationItem({
    required this.title,
    required this.icon,
    required this.permission,
    this.section = 'General',
  });
}

class AppShell extends StatefulWidget {
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final GlobalKey<ScaffoldState> scaffoldKey;
  final ValueChanged<bool> onDrawerChanged;
  final Widget child;

  const AppShell({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.scaffoldKey,
    required this.onDrawerChanged,
    required this.child,
  });

  /// Screens the phone bottom bar jumps to: Home, Students, Attendance, Homework.
  /// These are positions in the full screen list, not positions in the bar.
  static const List<int> bottomBarScreens = [0, 1, 5, 6];

  static const List<NavDestinationItem> destinations = [
    NavDestinationItem(
      title: 'Dashboard',
      icon: Icons.grid_view_rounded,
      permission: 'dashboard.view',
      section: 'Overview',
    ),
    NavDestinationItem(
      title: 'Students',
      icon: Icons.people_alt_rounded,
      permission: 'students.view',
      section: 'Academics',
    ),
    NavDestinationItem(
      title: 'Faculty',
      icon: Icons.badge_rounded,
      permission: 'teachers.view',
      section: 'Academics',
    ),
    NavDestinationItem(
      title: 'Classes',
      icon: Icons.meeting_room_rounded,
      permission: 'classes.view',
      section: 'Academics',
    ),
    NavDestinationItem(
      title: 'Timetable',
      icon: Icons.calendar_month_rounded,
      permission: 'timetable.view',
      section: 'Academics',
    ),
    NavDestinationItem(
      title: 'Attendance',
      icon: Icons.fact_check_rounded,
      permission: 'attendance.view',
      section: 'Academics',
    ),
    NavDestinationItem(
      title: 'LMS Homework',
      icon: Icons.auto_stories_rounded,
      permission: 'assignments.view',
      section: 'Academics',
    ),
    NavDestinationItem(
      title: 'Exams & Grades',
      icon: Icons.workspace_premium_rounded,
      permission: 'exams.view',
      section: 'Academics',
    ),
    NavDestinationItem(
      title: 'Fees & Billing',
      icon: Icons.receipt_long_rounded,
      permission: 'fees.view',
      section: 'Management',
    ),
    NavDestinationItem(
      title: 'Library',
      icon: Icons.local_library_rounded,
      permission: 'library.view',
      section: 'Management',
    ),
    NavDestinationItem(
      title: 'Notice Board',
      icon: Icons.campaign_rounded,
      permission: 'notices.view',
      section: 'Communication',
    ),
    NavDestinationItem(
      title: 'Campus Chat',
      icon: Icons.chat_bubble_outline_rounded,
      permission: 'chat.use',
      section: 'Communication',
    ),
    NavDestinationItem(
      title: 'Settings',
      icon: Icons.settings_rounded,
      permission: 'settings.view',
      section: 'Preferences',
    ),
    NavDestinationItem(
      title: 'Staff Ops',
      icon: Icons.engineering_rounded,
      permission: 'teachers.view',
      section: 'Operations',
    ),
    NavDestinationItem(
      title: 'Student Services',
      icon: Icons.card_membership_rounded,
      permission: 'students.view',
      section: 'Services',
    ),
    NavDestinationItem(
      title: 'Platform Governance',
      icon: Icons.admin_panel_settings_rounded,
      permission: 'settings.manage',
      section: 'Platform',
    ),
    NavDestinationItem(
      title: 'Communications',
      icon: Icons.mark_email_read_rounded,
      permission: 'communications.view',
      section: 'Communication',
    ),
    NavDestinationItem(
      title: 'Promotions',
      icon: Icons.upgrade_rounded,
      permission: 'promotions.view',
      section: 'Academics',
    ),
    NavDestinationItem(
      title: 'Holidays',
      icon: Icons.beach_access_rounded,
      permission: 'events.view',
      section: 'Academics',
    ),
    NavDestinationItem(
      title: 'Events',
      icon: Icons.event_note_rounded,
      permission: 'events.view',
      section: 'Academics',
    ),
    NavDestinationItem(
      title: 'Inter-school events',
      icon: Icons.public_rounded,
      permission: 'events.manage',
      section: 'Academics',
    ),
    NavDestinationItem(
      title: 'Transport',
      icon: Icons.directions_bus_rounded,
      permission: 'students.view',
      section: 'Operations',
    ),
    NavDestinationItem(
      title: 'Hostel',
      icon: Icons.apartment_rounded,
      permission: 'students.view',
      section: 'Operations',
    ),
    NavDestinationItem(
      title: 'Grade scales',
      icon: Icons.workspace_premium_rounded,
      permission: 'exams.view',
      section: 'Academics',
    ),
    NavDestinationItem(
      title: 'Revaluations',
      icon: Icons.fact_check_rounded,
      permission: 'exams.view',
      section: 'Academics',
    ),
    NavDestinationItem(
      title: 'Transcripts',
      icon: Icons.description_rounded,
      permission: 'exams.view',
      section: 'Academics',
    ),
    NavDestinationItem(
      title: 'Attendance fixes',
      icon: Icons.rule_rounded,
      permission: 'attendance.view',
      section: 'Academics',
    ),
    NavDestinationItem(
      title: 'Health records',
      icon: Icons.medical_information_rounded,
      permission: 'students.view',
      section: 'Services',
    ),
    NavDestinationItem(
      title: 'Awards and matches',
      icon: Icons.emoji_events_rounded,
      permission: 'students.view',
      section: 'Services',
    ),
    NavDestinationItem(
      title: 'Inventory',
      icon: Icons.inventory_2_rounded,
      permission: 'students.view',
      section: 'Operations',
    ),
    NavDestinationItem(
      title: 'Saved reports',
      icon: Icons.table_view_rounded,
      permission: 'reports.view',
      section: 'Management',
    ),
    NavDestinationItem(
      title: 'Programmes',
      icon: Icons.school_rounded,
      permission: 'classes.view',
      section: 'Academics',
    ),
    NavDestinationItem(
      title: 'Bells and rotation',
      icon: Icons.notifications_active_rounded,
      permission: 'settings.view',
      section: 'Operations',
    ),
    NavDestinationItem(
      title: 'Campus gate',
      icon: Icons.badge_rounded,
      permission: 'students.view',
      section: 'Operations',
    ),
  ];

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  bool _isCollapsed = false;
  bool _hasUserToggledCollapse = false;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 900;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Automatically default to collapsed for tablet/medium screens (900-1100px)
    // unless the user has explicitly clicked the collapse/expand toggle.
    if (!_hasUserToggledCollapse && isDesktop) {
      _isCollapsed = screenWidth < 1100;
    }

    final visibleDestinations = auth.isAuthenticated
        ? AppShell.destinations
            .where((d) => auth.hasPermission(d.permission))
            .toList()
        : AppShell.destinations;

    if (isDesktop) {
      // Desktop / Tablet Landscape Layout with modern Collapsible Sidebar
      return Scaffold(
        key: widget.scaffoldKey,
        body: Row(
          children: [
            // Left Collapsible Animated Sidebar
            AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeInOutCubic,
              width: _isCollapsed ? 76 : 260,
              decoration: BoxDecoration(
                color: isDark ? AppConstants.darkSurface : Colors.white,
                border: Border(
                  right: BorderSide(
                    color: isDark
                        ? AppConstants.darkBorder
                        : AppConstants.lightBorder,
                    width: 1,
                  ),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.03),
                    blurRadius: 10,
                    offset: const Offset(2, 0),
                  ),
                ],
              ),
              child: ClipRect(
                child: _SidebarView(
                  selectedIndex: widget.selectedIndex,
                  onDestinationSelected: widget.onDestinationSelected,
                  visibleDestinations: visibleDestinations,
                  isCollapsed: _isCollapsed,
                  onToggleCollapse: () {
                    setState(() {
                      _hasUserToggledCollapse = true;
                      _isCollapsed = !_isCollapsed;
                    });
                  },
                  isDrawer: false,
                ),
              ),
            ),

            // Main Content Area
            Expanded(child: widget.child),
          ],
        ),
      );
    } else {
      // Mobile / Compact Layout
      final currentTitle = AppShell.destinations.length > widget.selectedIndex
          ? AppShell.destinations[widget.selectedIndex].title
          : AppConstants.appName;

      return Scaffold(
        key: widget.scaffoldKey,
        onDrawerChanged: widget.onDrawerChanged,
        backgroundColor:
            isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
        appBar: AppBar(
          backgroundColor: isDark ? AppConstants.darkSurface : Colors.white,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.menu_rounded, size: 24),
            onPressed: () => widget.scaffoldKey.currentState?.openDrawer(),
            tooltip: 'Open navigation menu',
          ),
          centerTitle: true,
          title: widget.selectedIndex == 0
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const EduFlowLogo(size: 24),
                    const SizedBox(width: 8),
                    Text(
                      AppConstants.appName,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                        color: isDark ? Colors.white : const Color(0xFF1E1B4B),
                        letterSpacing: -0.3,
                      ),
                    ),
                  ],
                )
              : Text(
                  currentTitle,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                    color: isDark ? Colors.white : const Color(0xFF1E1B4B),
                  ),
                ),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Stack(
                alignment: Alignment.topRight,
                children: [
                  GestureDetector(
                    onTap: () => widget.scaffoldKey.currentState?.openDrawer(),
                    child: CircleAvatar(
                      radius: 17,
                      backgroundColor: Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.15),
                      child: Text(
                        auth.user?.fullName.isNotEmpty == true
                            ? auth.user!.fullName[0]
                            : 'U',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.primary,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isDark ? AppConstants.darkSurface : Colors.white,
                        width: 1.5,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        drawer: Drawer(
          elevation: 0,
          backgroundColor: isDark ? AppConstants.darkSurface : Colors.white,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.only(
              topRight: Radius.circular(20),
              bottomRight: Radius.circular(20),
            ),
          ),
          child: _SidebarView(
            selectedIndex: widget.selectedIndex,
            onDestinationSelected: (originalIndex) {
              Navigator.pop(context);
              widget.onDestinationSelected(originalIndex);
            },
            visibleDestinations: visibleDestinations,
            isCollapsed: false,
            onToggleCollapse: null,
            isDrawer: true,
          ),
        ),
        body: widget.child,
        bottomNavigationBar: Container(
          decoration: BoxDecoration(
            color: isDark ? AppConstants.darkSurface : Colors.white,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 16,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: NavigationBar(
            backgroundColor: isDark ? AppConstants.darkSurface : Colors.white,
            indicatorColor:
                Theme.of(context).colorScheme.primary.withValues(alpha: 0.14),
            selectedIndex:
                AppShell.bottomBarScreens.contains(widget.selectedIndex)
                    ? AppShell.bottomBarScreens.indexOf(widget.selectedIndex)
                    : AppShell.bottomBarScreens.length,
            onDestinationSelected: (i) {
              if (i < AppShell.bottomBarScreens.length) {
                widget.onDestinationSelected(AppShell.bottomBarScreens[i]);
              } else {
                widget.scaffoldKey.currentState?.openDrawer();
              }
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.grid_view_rounded),
                selectedIcon:
                    Icon(Icons.grid_view_rounded, color: Color(0xFF5B45E0)),
                label: 'Home',
              ),
              NavigationDestination(
                icon: Icon(Icons.people_alt_outlined),
                selectedIcon:
                    Icon(Icons.people_alt_rounded, color: Color(0xFF5B45E0)),
                label: 'Students',
              ),
              NavigationDestination(
                icon: Icon(Icons.fact_check_outlined),
                selectedIcon:
                    Icon(Icons.fact_check_rounded, color: Color(0xFF5B45E0)),
                label: 'Attendance',
              ),
              NavigationDestination(
                icon: Icon(Icons.menu_book_outlined),
                selectedIcon:
                    Icon(Icons.menu_book_rounded, color: Color(0xFF5B45E0)),
                label: 'Homework',
              ),
              NavigationDestination(
                icon: Icon(Icons.more_horiz_rounded),
                selectedIcon:
                    Icon(Icons.more_horiz_rounded, color: Color(0xFF5B45E0)),
                label: 'More',
              ),
            ],
          ),
        ),
      );
    }
  }
}

/// Unified, modern sidebar view used for Desktop/Tablet left rail and Mobile Drawer
class _SidebarView extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final List<NavDestinationItem> visibleDestinations;
  final bool isCollapsed;
  final VoidCallback? onToggleCollapse;
  final bool isDrawer;

  const _SidebarView({
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.visibleDestinations,
    required this.isCollapsed,
    required this.onToggleCollapse,
    required this.isDrawer,
  });

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).colorScheme.primary;

    // Group visible destinations by section
    final Map<String, List<NavDestinationItem>> groupedDestinations = {};
    for (final item in visibleDestinations) {
      groupedDestinations.putIfAbsent(item.section, () => []).add(item);
    }

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Sidebar Header (Brand & Collapse toggle / Close button)
          _SidebarHeader(
            isCollapsed: isCollapsed,
            isDrawer: isDrawer,
            onToggleCollapse: onToggleCollapse,
            auth: auth,
            isDark: isDark,
            onOpenSettings: onDestinationSelected,
          ),

          // 2. Campus Switcher
          if (auth.campuses.length > 1)
            isCollapsed
                ? Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Center(
                      child: PopupMenuButton<int>(
                        tooltip:
                            'Campus: ${auth.currentCampus?.name ?? "Main Campus"}',
                        offset: const Offset(52, 0),
                        color: isDark ? AppConstants.darkSurface : Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: isDark
                                ? AppConstants.darkBorder
                                : AppConstants.lightBorder,
                          ),
                        ),
                        icon: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.05)
                                : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: isDark
                                  ? AppConstants.darkBorder
                                  : AppConstants.lightBorder,
                              width: 1,
                            ),
                          ),
                          child: Icon(
                            Icons.apartment_rounded,
                            size: 16,
                            color: primaryColor,
                          ),
                        ),
                        itemBuilder: (ctx) => auth.campuses.map((c) {
                          final isCurrent = c.id == auth.activeCampusId;
                          return PopupMenuItem<int>(
                            value: c.id,
                            child: Row(
                              children: [
                                Icon(
                                  Icons.apartment_rounded,
                                  size: 16,
                                  color: isCurrent
                                      ? primaryColor
                                      : (isDark
                                          ? Colors.grey
                                          : Colors.grey.shade600),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    c.name,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: isCurrent
                                          ? FontWeight.bold
                                          : FontWeight.normal,
                                      color: isCurrent ? primaryColor : null,
                                    ),
                                  ),
                                ),
                                if (isCurrent)
                                  Icon(Icons.check_rounded,
                                      size: 16, color: primaryColor),
                              ],
                            ),
                          );
                        }).toList(),
                        onSelected: (id) => auth.switchCampus(id),
                      ),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 2),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.05)
                            : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isDark
                              ? AppConstants.darkBorder
                              : AppConstants.lightBorder,
                          width: 1,
                        ),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          isExpanded: true,
                          value: auth.activeCampusId,
                          icon: Icon(
                            Icons.unfold_more_rounded,
                            size: 18,
                            color: isDark
                                ? Colors.grey.shade400
                                : Colors.grey.shade600,
                          ),
                          items: auth.campuses.map((c) {
                            return DropdownMenuItem<int>(
                              value: c.id,
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.apartment_rounded,
                                    size: 15,
                                    color: primaryColor,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      c.name,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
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

          Divider(
            height: 1,
            thickness: 1,
            color: isDark ? AppConstants.darkBorder : AppConstants.lightBorder,
          ),

          // 3. Scrollable Sectioned Menu Items
          Expanded(
            child: ListView(
              padding: EdgeInsets.symmetric(
                vertical: 8,
                horizontal: isCollapsed ? 6 : 8,
              ),
              children: [
                ...groupedDestinations.entries.map((entry) {
                  final sectionName = entry.key;
                  final items = entry.value;

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Section Header or Divider
                      if (!isCollapsed)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
                          child: Text(
                            sectionName.toUpperCase(),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.1,
                              color: isDark
                                  ? const Color(0xFF64748B)
                                  : const Color(0xFF94A3B8),
                            ),
                          ),
                        )
                      else if (groupedDestinations.keys.first != sectionName)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          child: Divider(
                            height: 1,
                            thickness: 1,
                            color: isDark
                                ? const Color(0xFF334155)
                                : const Color(0xFFE2E8F0),
                          ),
                        ),

                      // Section Items
                      ...items.map((item) {
                        final originalIndex =
                            AppShell.destinations.indexOf(item);
                        final isSelected = selectedIndex == originalIndex;

                        return _SidebarNavItem(
                          item: item,
                          isSelected: isSelected,
                          isCollapsed: isCollapsed,
                          primaryColor: primaryColor,
                          isDark: isDark,
                          onTap: () => onDestinationSelected(originalIndex),
                        );
                      }),
                    ],
                  );
                }),
              ],
            ),
          ),

          // 4. Redesigned Profile Section
          _SidebarProfileCard(
            auth: auth,
            isCollapsed: isCollapsed,
            isDark: isDark,
            primaryColor: primaryColor,
          ),
        ],
      ),
    );
  }
}

/// Header containing EduFlow logo, brand name, and expand/collapse or drawer close button
class _SidebarHeader extends StatelessWidget {
  final bool isCollapsed;
  final bool isDrawer;
  final VoidCallback? onToggleCollapse;
  final AuthProvider auth;
  final bool isDark;
  final ValueChanged<int>? onOpenSettings;

  const _SidebarHeader({
    required this.isCollapsed,
    required this.isDrawer,
    required this.onToggleCollapse,
    required this.auth,
    required this.isDark,
    this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    if (isCollapsed) {
      return Container(
        height: 68,
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onToggleCollapse,
          child: Tooltip(
            message: 'Expand sidebar',
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const EduFlowLogo(size: 28),
                  const SizedBox(height: 3),
                  Icon(
                    Icons.keyboard_double_arrow_right_rounded,
                    size: 15,
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 68,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      alignment: Alignment.centerLeft,
      child: Row(
        children: [
          const EduFlowLogo(size: 34),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  auth.org?.name ?? AppConstants.appName,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                    letterSpacing: -0.2,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 1),
                Text(
                  auth.currentCampus?.name ?? 'Main Campus',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: isDark
                        ? const Color(0xFF94A3B8)
                        : const Color(0xFF64748B),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if ((auth.user?.permissions.contains('settings.view') ?? false))
            IconButton(
              icon: const Icon(Icons.settings_rounded, size: 20),
              tooltip: 'Institution settings',
              onPressed: () => onOpenSettings?.call(12),
              style: IconButton.styleFrom(
                backgroundColor: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : const Color(0xFFF1F5F9),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.all(6),
                minimumSize: const Size(32, 32),
              ),
            ),
          if (isDrawer)
            IconButton(
              icon: const Icon(Icons.close_rounded, size: 20),
              tooltip: 'Close menu',
              onPressed: () => Navigator.pop(context),
            )
          else if (onToggleCollapse != null)
            IconButton(
              icon: const Icon(Icons.menu_open_rounded, size: 20),
              tooltip: 'Collapse sidebar',
              onPressed: onToggleCollapse,
              style: IconButton.styleFrom(
                backgroundColor: isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : const Color(0xFFF1F5F9),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.all(6),
                minimumSize: const Size(32, 32),
              ),
            ),
        ],
      ),
    );
  }
}

/// A modern, interactive sidebar navigation item with active indicator and smooth hover transition
class _SidebarNavItem extends StatefulWidget {
  final NavDestinationItem item;
  final bool isSelected;
  final bool isCollapsed;
  final Color primaryColor;
  final bool isDark;
  final VoidCallback onTap;

  const _SidebarNavItem({
    required this.item,
    required this.isSelected,
    required this.isCollapsed,
    required this.primaryColor,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_SidebarNavItem> createState() => _SidebarNavItemState();
}

class _SidebarNavItemState extends State<_SidebarNavItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isSelected = widget.isSelected;
    final isDark = widget.isDark;
    final primaryColor = widget.primaryColor;

    // Distinct background color styling
    Color backgroundColor;
    if (isSelected) {
      backgroundColor = isDark
          ? primaryColor.withValues(alpha: 0.22)
          : primaryColor.withValues(alpha: 0.11);
    } else if (_isHovered) {
      backgroundColor = isDark
          ? Colors.white.withValues(alpha: 0.05)
          : const Color(0xFFF1F5F9);
    } else {
      backgroundColor = Colors.transparent;
    }

    // Border styling
    final border = Border.all(
      color: isSelected
          ? (isDark
              ? primaryColor.withValues(alpha: 0.35)
              : primaryColor.withValues(alpha: 0.22))
          : (_isHovered
              ? (isDark ? Colors.white10 : const Color(0xFFE2E8F0))
              : Colors.transparent),
      width: 1,
    );

    // Icon & Text colors
    final iconColor = isSelected
        ? primaryColor
        : (_isHovered
            ? (isDark ? Colors.white : const Color(0xFF0F172A))
            : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)));

    final textColor = isSelected
        ? primaryColor
        : (_isHovered
            ? (isDark ? Colors.white : const Color(0xFF0F172A))
            : (isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155)));

    final content = AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeInOutCubic,
      margin: EdgeInsets.symmetric(
        vertical: 2.5,
        horizontal: widget.isCollapsed ? 3 : 4,
      ),
      padding: EdgeInsets.symmetric(
        horizontal: widget.isCollapsed ? 0 : 10,
        vertical: widget.isCollapsed ? 8 : 8,
      ),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(10),
        border: border,
      ),
      child: widget.isCollapsed
          ? SizedBox(
              height: 28,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (isSelected)
                    Positioned(
                      left: 2,
                      top: 4,
                      bottom: 4,
                      child: Container(
                        width: 3.5,
                        decoration: BoxDecoration(
                          color: primaryColor,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                  Icon(
                    widget.item.icon,
                    size: 20,
                    color: iconColor,
                  ),
                ],
              ),
            )
          : Row(
              children: [
                // Active indicator bar
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeInOutCubic,
                  width: 3.5,
                  height: isSelected ? 18 : 0,
                  decoration: BoxDecoration(
                    color: primaryColor,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
                SizedBox(width: isSelected ? 8 : 4),

                // Modern Icon
                Icon(
                  widget.item.icon,
                  size: 20,
                  color: iconColor,
                ),
                const SizedBox(width: 10),

                // Item Title Typography
                Expanded(
                  child: Text(
                    widget.item.title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w500,
                      color: textColor,
                      letterSpacing: -0.1,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),

                // Active dot indicator when selected
                if (isSelected)
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: primaryColor,
                    ),
                  ),
              ],
            ),
    );

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        behavior: HitTestBehavior.opaque,
        child: widget.isCollapsed
            ? Tooltip(
                message: widget.item.title,
                preferBelow: false,
                verticalOffset: 0,
                margin: const EdgeInsets.only(left: 14),
                child: content,
              )
            : content,
      ),
    );
  }
}

/// Redesigned profile section with Avatar, Username, Role badge, and Theme/Account quick actions
class _SidebarProfileCard extends StatelessWidget {
  final AuthProvider auth;
  final bool isCollapsed;
  final bool isDark;
  final Color primaryColor;

  const _SidebarProfileCard({
    required this.auth,
    required this.isCollapsed,
    required this.isDark,
    required this.primaryColor,
  });

  @override
  Widget build(BuildContext context) {
    final user = auth.user;
    final fullName = user?.fullName.isNotEmpty == true ? user!.fullName : 'User';
    final roleName = user?.roleName.isNotEmpty == true ? user!.roleName : 'Faculty';
    final initial = fullName[0].toUpperCase();

    final avatar = Stack(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                primaryColor,
                AppConstants.darken(primaryColor, 0.18),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: primaryColor.withValues(alpha: 0.25),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Text(
            initial,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
        ),
        Positioned(
          right: 0,
          bottom: 0,
          child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: const Color(0xFF10B981),
              shape: BoxShape.circle,
              border: Border.all(
                color: isDark ? AppConstants.darkSurface : Colors.white,
                width: 1.5,
              ),
            ),
          ),
        ),
      ],
    );

    if (isCollapsed) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: isDark ? AppConstants.darkBorder : AppConstants.lightBorder,
            ),
          ),
        ),
        child: Center(
          child: PopupMenuButton<int>(
            tooltip: 'User menu ($fullName)',
            offset: const Offset(56, -60),
            color: isDark ? AppConstants.darkSurface : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(
                color:
                    isDark ? AppConstants.darkBorder : AppConstants.lightBorder,
              ),
            ),
            itemBuilder: (ctx) => [
              PopupMenuItem(
                enabled: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fullName,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      roleName,
                      style: TextStyle(
                        fontSize: 11,
                        color: primaryColor,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              PopupMenuItem(
                value: 1,
                child: Row(
                  children: [
                    Icon(
                      auth.isDarkMode
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Text(auth.isDarkMode ? 'Light Mode' : 'Dark Mode'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 2,
                child: const Row(
                  children: [
                    Icon(Icons.lock_reset_outlined, size: 18),
                    SizedBox(width: 10),
                    Text('Change Password'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 3,
                child: const Row(
                  children: [
                    Icon(Icons.logout_outlined, size: 18, color: Colors.red),
                    SizedBox(width: 10),
                    Text('Sign Out', style: TextStyle(color: Colors.red)),
                  ],
                ),
              ),
            ],
            onSelected: (val) {
              if (val == 1) {
                auth.toggleDarkMode();
              } else if (val == 2) {
                showChangePassword(context);
              } else if (val == 3) {
                auth.logout();
              }
            },
            child: avatar,
          ),
        ),
      );
    }

    // Expanded Profile Card
    return Container(
      margin: const EdgeInsets.all(10),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.04)
            : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark ? AppConstants.darkBorder : AppConstants.lightBorder,
          width: 1,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              avatar,
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      fullName,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: primaryColor.withValues(
                          alpha: isDark ? 0.25 : 0.12,
                        ),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        roleName,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: primaryColor,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Divider(
            height: 1,
            thickness: 1,
            color: isDark
                ? AppConstants.darkBorder.withValues(alpha: 0.5)
                : AppConstants.lightBorder,
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              IconButton(
                icon: Icon(
                  auth.isDarkMode
                      ? Icons.light_mode_rounded
                      : Icons.dark_mode_rounded,
                  size: 18,
                  color: isDark ? Colors.amber.shade300 : const Color(0xFF64748B),
                ),
                onPressed: () => auth.toggleDarkMode(),
                tooltip: auth.isDarkMode ? 'Switch to Light' : 'Switch to Dark',
                style: IconButton.styleFrom(
                  minimumSize: const Size(32, 32),
                  padding: EdgeInsets.zero,
                ),
              ),
              IconButton(
                icon: Icon(
                  Icons.lock_reset_rounded,
                  size: 18,
                  color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                ),
                onPressed: () => showChangePassword(context),
                tooltip: 'Change password',
                style: IconButton.styleFrom(
                  minimumSize: const Size(32, 32),
                  padding: EdgeInsets.zero,
                ),
              ),
              IconButton(
                icon: const Icon(
                  Icons.logout_rounded,
                  size: 18,
                  color: Color(0xFFEF4444),
                ),
                onPressed: () => auth.logout(),
                tooltip: 'Sign out',
                style: IconButton.styleFrom(
                  minimumSize: const Size(32, 32),
                  padding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
