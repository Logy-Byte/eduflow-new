import 'package:eduflow_app/core/responsive_layout.dart';

import 'eduflow_keyboard_aware.dart';

import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/physics.dart';
import 'package:provider/provider.dart';

import '../core/constants.dart';
import '../state/auth_provider.dart';
import 'eduflow_logo.dart';
import 'change_password_form.dart';
import 'rounded_expandable_search.dart';
import 'eduflow_scroll_fab.dart';
import 'eduflow_thin_scrollbar.dart';
import 'theme_mode_reveal.dart';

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
  final ValueChanged<bool>? onWorkspaceBackAvailabilityChanged;
  final Widget child;

  const AppShell({
    super.key,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.scaffoldKey,
    required this.onDrawerChanged,
    this.onWorkspaceBackAvailabilityChanged,
    required this.child,
  });

  /// Preferred phone destinations in their original route order.
  /// These are positions in the full screen list, not positions in the bar.
  static const List<int> bottomBarScreens = [0, 1, 2, 3, 4];

  /// Insets for content that can scroll underneath the phone capsule.
  /// Explicitly padded scrollables should use [floatingBarPadding] for
  /// their bottom tail. Independent pushed pages and desktop return zero.
  static double floatingBarInset(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_FloatingBarScope>()?.inset ??
      0;

  /// Replaces (does not stack on top of) an existing bottom tail.
  static double floatingBarPadding(BuildContext context, double existing) {
    final inset = floatingBarInset(context);
    return inset == 0
        ? existing
        : (existing > inset + 12 ? existing : inset + 12);
  }

  /// Compact portrait tablets reserve the floating action's actual
  /// viewport area; phones retain their scroll-through tail.
  static double tabletFabViewportClearance(
    BuildContext context, {
    required bool hasFab,
  }) {
    final width = MediaQuery.sizeOf(context).width;
    final inset = floatingBarInset(context);
    return hasFab &&
            inset > 0 &&
            width >= EduFlowResponsive.tabletBreakpoint &&
            !EduFlowResponsive.usesDesktopRail(width)
        ? inset + 72
        : 0;
  }

  /// Leave room for both the glass navigation and the floating Add control, not
  /// just the larger of the two. The final row/footer must scroll above both.
  static double floatingFabPadding(
    BuildContext context, {
    required bool hasFab,
  }) =>
      floatingBarInset(context) + (hasFab ? 92 : 16);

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
      section: 'Assessments',
    ),
    NavDestinationItem(
      title: 'Fees & Billing',
      icon: Icons.receipt_long_rounded,
      permission: 'fees.view',
      section: 'Finance',
    ),
    NavDestinationItem(
      title: 'Library',
      icon: Icons.local_library_rounded,
      permission: 'library.view',
      section: 'Student services',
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
      section: 'Campus operations',
    ),
    NavDestinationItem(
      title: 'Student Services',
      icon: Icons.card_membership_rounded,
      permission: 'students.view',
      section: 'Student services',
    ),
    NavDestinationItem(
      title: 'Platform Governance',
      icon: Icons.admin_panel_settings_rounded,
      permission: 'settings.manage',
      section: 'Administration',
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
      section: 'Assessments',
    ),
    NavDestinationItem(
      title: 'Holidays',
      icon: Icons.beach_access_rounded,
      permission: 'events.view',
      section: 'Campus life',
    ),
    NavDestinationItem(
      title: 'Events',
      icon: Icons.event_available_rounded,
      permission: 'events.view',
      section: 'Campus life',
    ),
    NavDestinationItem(
      title: 'Inter-school events',
      icon: Icons.public_rounded,
      permission: 'events.manage',
      section: 'Campus life',
    ),
    NavDestinationItem(
      title: 'Transport',
      icon: Icons.directions_bus_rounded,
      permission: 'students.view',
      section: 'Campus operations',
    ),
    NavDestinationItem(
      title: 'Hostel',
      icon: Icons.apartment_rounded,
      permission: 'students.view',
      section: 'Campus operations',
    ),
    NavDestinationItem(
      title: 'Grade scales',
      icon: Icons.leaderboard_outlined,
      permission: 'exams.view',
      section: 'Assessments',
    ),
    NavDestinationItem(
      title: 'Revaluations',
      icon: Icons.edit_note_rounded,
      permission: 'exams.view',
      section: 'Assessments',
    ),
    NavDestinationItem(
      title: 'Transcripts',
      icon: Icons.description_rounded,
      permission: 'exams.view',
      section: 'Assessments',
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
      section: 'Student services',
    ),
    NavDestinationItem(
      title: 'Awards and matches',
      icon: Icons.emoji_events_rounded,
      permission: 'students.view',
      section: 'Campus life',
    ),
    NavDestinationItem(
      title: 'Inventory',
      icon: Icons.inventory_2_rounded,
      permission: 'students.view',
      section: 'Campus operations',
    ),
    NavDestinationItem(
      title: 'Saved reports',
      icon: Icons.table_view_rounded,
      permission: 'reports.view',
      section: 'Reports and compliance',
    ),
    NavDestinationItem(
      title: 'Programmes',
      icon: Icons.school_rounded,
      permission: 'classes.view',
      section: 'Academics',
    ),
    NavDestinationItem(
      title: 'Bells and rotation',
      icon: Icons.notifications_paused_outlined,
      permission: 'settings.view',
      section: 'Academics',
    ),
    // Keep this sequence aligned with MainNavigationHub._screenFor. The
    // navigation audit asserts the actual screen for each named destination.
    NavDestinationItem(
      title: 'API keys',
      icon: Icons.key_rounded,
      permission: 'settings.manage',
      section: 'Administration',
    ),
    NavDestinationItem(
      title: 'Two-factor sign-in',
      icon: Icons.lock_person_outlined,
      permission: 'settings.view',
      section: 'Preferences',
    ),
    NavDestinationItem(
      title: 'Push notifications',
      icon: Icons.notifications_active_outlined,
      permission: 'settings.view',
      section: 'Preferences',
    ),
    NavDestinationItem(
      title: 'Campus gate',
      icon: Icons.door_front_door_outlined,
      permission: 'students.view',
      section: 'Campus operations',
    ),
    NavDestinationItem(
      title: 'Campus operations',
      icon: Icons.domain_add_rounded,
      permission: 'students.view',
      section: 'Campus operations',
    ),
    NavDestinationItem(
      title: 'Compliance',
      icon: Icons.verified_rounded,
      permission: 'settings.view',
      section: 'Reports and compliance',
    ),
    NavDestinationItem(
      title: 'Report cards',
      icon: Icons.assignment_rounded,
      permission: 'reports.view',
      section: 'Assessments',
    ),
    NavDestinationItem(
      title: 'Board result imports',
      icon: Icons.upload_file_rounded,
      permission: 'exams.manage',
      section: 'Assessments',
    ),

    NavDestinationItem(
      title: 'Teacher substitution',
      icon: Icons.swap_horiz_rounded,
      permission: 'timetable.manage',
      section: 'Academics',
    ),
    NavDestinationItem(
      title: 'Concessions',
      icon: Icons.payments_outlined,
      permission: 'fees.manage',
      section: 'Finance',
    ),
    NavDestinationItem(
      title: 'Accounting export',
      icon: Icons.download_rounded,
      permission: 'fees.manage',
      section: 'Finance',
    ),
    NavDestinationItem(
      title: 'Staff documents',
      icon: Icons.folder_shared_outlined,
      permission: 'settings.manage',
      section: 'Campus operations',
    ),
    NavDestinationItem(
      title: 'Recruitment',
      icon: Icons.person_search_rounded,
      permission: 'settings.manage',
      section: 'Campus operations',
    ),
    NavDestinationItem(
      title: 'Library scan desk',
      icon: Icons.qr_code_scanner_rounded,
      permission: 'library.issue',
      section: 'Student services',
    ),
    NavDestinationItem(
      title: 'Guardians',
      icon: Icons.family_restroom_rounded,
      permission: 'students.view',
      section: 'Student services',
    ),
    NavDestinationItem(
      title: 'Admissions',
      icon: Icons.how_to_reg_rounded,
      permission: 'students.view',
      section: 'Student services',
    ),
    NavDestinationItem(
      title: 'ID cards',
      icon: Icons.assignment_ind_rounded,
      permission: 'students.view',
      section: 'Student services',
    ),
    NavDestinationItem(
      title: 'Backups',
      icon: Icons.backup_outlined,
      permission: 'settings.manage',
      section: 'Administration',
    ),
  ];

  /// These existing destinations are discoverable inside Settings and
  /// remain available to authorized Home search and deep links. They are
  /// omitted from the independent sidebar to avoid duplicate settings rows.
  static const Set<int> settingsNestedDestinations = {34, 35};

  /// Display order is deliberately independent of route IDs and bottom tabs.
  static const List<int> sidebarOrder = [
    // Overview
    0,
    // Academics
    1, 2, 3, 31, 4, 32, 5, 26, 6, 41,
    // Assessments
    7, 23, 24, 25, 39, 40, 17,
    // Student services
    14, 27, 9, 46, 47, 48, 49,
    // Campus life
    18, 19, 20, 28,
    // Campus operations
    13, 21, 22, 29, 36, 37, 44, 45,
    // Communication
    10, 16, 11,
    // Finance
    8, 42, 43,
    // Reports and compliance
    30, 38,
    // Administration
    15, 33, 50,
    // Preferences
    12,
  ];

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  bool _isCollapsed = false;
  // The route body lives under different responsive shell structures. A
  // stable GlobalKey lets Flutter reparent it without disposing its page,
  // filters, selections or nested tab controllers when the width changes.
  final _routeContentKey = GlobalKey(debugLabel: 'shell-route-content');
  final _workspaceKey = GlobalKey<_WorkspaceNavigatorState>();

  void _onDrawerChanged(bool open) {
    _workspaceKey.currentState?.drawerChanged(open);
    widget.onDrawerChanged(open);
  }

  Future<void> _selectFromRail(int index) async {
    final workspace = _workspaceKey.currentState;
    if (workspace == null || !await workspace.returnToRoot()) return;
    if (mounted) widget.onDestinationSelected(index);
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = EduFlowResponsive.usesDesktopRail(screenWidth);
    final railWidth = EduFlowResponsive.railWidth(
      screenWidth,
      collapsed: _isCollapsed,
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Desktop navigation is expanded by default, including small laptops.
    // The compact rail is an explicit user choice.

    final visibleDestinations = auth.isAuthenticated
        ? AppShell.destinations
            .where((d) => auth.hasPermission(d.permission))
            .toList()
        : AppShell.destinations;

    final phoneRoutes = [
      ...AppShell.bottomBarScreens,
      5,
      6,
      7,
      10,
      11,
      8,
      9,
      12,
      13,
      14,
      15,
      16,
      17,
      18,
      19,
      20,
      21,
      22,
      23,
      24,
      25,
      26,
    ]
        .where(
          (i) => visibleDestinations.contains(AppShell.destinations[i]),
        )
        .take(5)
        .toList();
    // The fifth slot is contextual: preserve the permission-filtered four
    // primary routes and promote any sidebar destination into that slot.
    // Returning to a preferred route restores the default fifth destination.
    final activeRoute =
        AppShell.settingsNestedDestinations.contains(widget.selectedIndex)
            ? 12
            : widget.selectedIndex;
    if (!phoneRoutes.contains(activeRoute) &&
        activeRoute >= 0 &&
        activeRoute < AppShell.destinations.length &&
        visibleDestinations.contains(AppShell.destinations[activeRoute])) {
      if (phoneRoutes.length == 5) {
        phoneRoutes[4] = activeRoute;
      } else {
        phoneRoutes.add(activeRoute);
      }
    }
    final isHome = widget.selectedIndex == 0;
    Drawer navigationDrawer() => Drawer(
          elevation: 0,
          backgroundColor:
              isDark ? AppConstants.darkSurface : const Color(0xFFF3F5F7),
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.only(
              topRight: Radius.circular(20),
              bottomRight: Radius.circular(20),
            ),
          ),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: MediaQuery.disableAnimationsOf(context) ||
                    MediaQuery.accessibleNavigationOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 460),
            curve: Curves.easeOutCubic,
            builder: (_, value, child) => ClipRect(
              child: Transform.translate(
                offset: Offset(
                  (Directionality.of(context) == TextDirection.rtl ? 1 : -1) *
                      16 *
                      (1 - value),
                  0,
                ),
                // Desktop navigation labels remain fully opaque even while
                // a drawer moves. Phones retain the existing reveal.
                child: isDesktop
                    ? child
                    : Opacity(opacity: .6 + .4 * value, child: child),
              ),
            ),
            child: _SidebarView(
              selectedIndex: activeRoute,
              onDestinationSelected: (originalIndex) {
                widget.scaffoldKey.currentState?.closeDrawer();
                widget.onDestinationSelected(originalIndex);
              },
              visibleDestinations: visibleDestinations,
              isCollapsed: false,
              onToggleCollapse: null,
              isDrawer: true,
            ),
          ),
        );
    final currentTitle = AppShell.destinations.length > widget.selectedIndex
        ? AppShell.destinations[widget.selectedIndex].title
        : AppConstants.appName;
    Widget routeContent() => KeyedSubtree(
          key: _routeContentKey,
          child: EduFlowKeyboardAware(
            child: EduFlowScrollFabScope(
              identity: widget.selectedIndex,
              child: widget.child,
            ),
          ),
        );
    PreferredSizeWidget homeBar({String? title}) => _HomeNavigationBar(
          key: ValueKey('shell-header-${title ?? "home"}'),
          viewportWidth: screenWidth,
          title: title,
          showSearch: isHome,
          destinations: visibleDestinations,
          onMenu: isDesktop
              ? null
              : () => widget.scaffoldKey.currentState?.openDrawer(),
          onNavigate: widget.onDestinationSelected,
        );

    if (isDesktop) {
      // Desktop / Tablet Landscape Layout with modern Collapsible Sidebar
      final railDuration = MediaQuery.disableAnimationsOf(context) ||
              MediaQuery.accessibleNavigationOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 220);
      final scheme = Theme.of(context).colorScheme;
      final root = Scaffold(
        key: widget.scaffoldKey,
        appBar: homeBar(title: isHome ? null : currentTitle),
        onDrawerChanged: _onDrawerChanged,
        body: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: EduFlowResponsive.desktopContentGutter,
          ),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              key: const ValueKey('desktop-content-measure'),
              constraints: BoxConstraints(
                maxWidth: isHome
                    ? EduFlowResponsive.desktopContentMaxWidth
                    : EduFlowResponsive.directoryMaxWidth,
              ),
              child: SizedBox.expand(child: routeContent()),
            ),
          ),
        ),
      );
      // The rail is OUTSIDE the workspace Navigator. Every detail/form route
      // pushes inside the right area; the desktop chrome remains mounted.
      return Material(
        color:
            isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Row(
              // Paint the workspace before the navigation rail. ModalRoute's
              // semantics blocker may otherwise hide a previously painted rail
              // from assistive technology while the rail is visibly present.
              textDirection: Directionality.of(context) == TextDirection.ltr
                  ? TextDirection.rtl
                  : TextDirection.ltr,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Full right-hand workspace: the header starts after the rail,
                // and each route owns only its content within this navigator.
                Expanded(
                  key: const ValueKey('desktop-content'),
                  child: _WorkspaceNavigator(
                    key: _workspaceKey,
                    root: root,
                    onCanPopChanged: widget.onWorkspaceBackAvailabilityChanged,
                    onCloseDrawer: () =>
                        widget.scaffoldKey.currentState?.closeDrawer(),
                  ),
                ),
                // Left Collapsible Animated Sidebar
                AnimatedContainer(
                  duration: railDuration,
                  curve: Curves.easeInOutCubic,
                  width: railWidth,
                  decoration: BoxDecoration(
                    color: isDark
                        ? AppConstants.darkSurface
                        : const Color(0xFFF3F5F7),
                    border: BorderDirectional(
                      end: BorderSide(
                        color: isDark
                            ? AppConstants.darkBorder
                            : AppConstants.lightBorder,
                        width: 1,
                      ),
                    ),
                    // A crisp one-pixel divider, no blurred desktop rail edge.
                    boxShadow: const [],
                  ),
                  child: ClipRect(
                    child: OverflowBox(
                      alignment: AlignmentDirectional.centerStart,
                      minWidth: railWidth - 1,
                      maxWidth: railWidth - 1,
                      child: _SidebarView(
                        selectedIndex: activeRoute,
                        onDestinationSelected: _selectFromRail,
                        visibleDestinations: visibleDestinations,
                        isCollapsed: _isCollapsed,
                        onToggleCollapse: null,
                        isDrawer: false,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            AnimatedPositionedDirectional(
              key: const ValueKey('sidebar-divider-control'),
              duration: railDuration,
              curve: Curves.easeInOutCubic,
              start: railWidth - 20,
              top: EduFlowResponsive.desktopHeaderHeight + 10,
              width: 40,
              height: 40,
              child: Material(
                color: scheme.surfaceContainerLow,
                shape: CircleBorder(
                  side: BorderSide(color: scheme.outlineVariant),
                ),
                child: IconButton(
                  tooltip: _isCollapsed ? 'Expand sidebar' : 'Collapse sidebar',
                  style: IconButton.styleFrom(
                    shape: const CircleBorder(),
                    padding: EdgeInsets.zero,
                    minimumSize: const Size.square(40),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    hoverColor: scheme.primary.withValues(alpha: .09),
                  ),
                  onPressed: () => setState(() => _isCollapsed = !_isCollapsed),
                  icon: EduFlowIcon(
                    _isCollapsed
                        ? Icons.chevron_right_rounded
                        : Icons.chevron_left_rounded,
                    size: 20,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    } else {
      // Mobile / Compact Layout
      final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
      final root = Scaffold(
        key: widget.scaffoldKey,
        // Keep the actual Scaffold navigation slot for routes and keyboard,
        // but paint page content beneath its transparent outer margins.
        // Keep this stable across keyboard changes so body state/focus survives.
        extendBody: true,
        onDrawerChanged: _onDrawerChanged,
        backgroundColor:
            isDark ? AppConstants.darkBackground : AppConstants.lightBackground,
        appBar: homeBar(title: isHome ? null : currentTitle),
        drawer: navigationDrawer(),
        body: Builder(
          builder: (bodyContext) {
            // Scaffold.extendBody provides its measured reservation in padding.
            // Also propagate it as viewPadding so nested Scaffold FABs stay
            // above the capsule instead of anchoring to the physical edge.
            final media = MediaQuery.of(bodyContext);
            final inset = keyboardVisible ? 0.0 : media.padding.bottom;
            final bottom = media.viewPadding.bottom > inset
                ? media.viewPadding.bottom
                : inset;
            return _FloatingBarScope(
              inset: inset,
              child: MediaQuery(
                data: media.copyWith(
                  viewPadding: media.viewPadding.copyWith(bottom: bottom),
                ),
                child: routeContent(),
              ),
            );
          },
        ),
        bottomNavigationBar: keyboardVisible || phoneRoutes.isEmpty
            ? null
            : _PhoneTabBar(
                routes: phoneRoutes,
                selectedIndex: phoneRoutes.indexOf(activeRoute),
                onDestinationSelected: (i) =>
                    widget.onDestinationSelected(phoneRoutes[i]),
              ),
      );
      return _WorkspaceNavigator(
        key: _workspaceKey,
        root: root,
        onCanPopChanged: widget.onWorkspaceBackAvailabilityChanged,
        onCloseDrawer: () => widget.scaffoldKey.currentState?.closeDrawer(),
      );
    }
  }
}

/// One real child navigator for the authenticated workspace. It moves between
/// compact full-screen and desktop right-pane constraints without discarding
/// the active detail stack. The root scaffold updates independently.
class _WorkspaceNavigator extends StatefulWidget {
  const _WorkspaceNavigator({
    super.key,
    required this.root,
    this.onCanPopChanged,
    required this.onCloseDrawer,
  });
  final Widget root;
  final ValueChanged<bool>? onCanPopChanged;
  final VoidCallback onCloseDrawer;
  @override
  State<_WorkspaceNavigator> createState() => _WorkspaceNavigatorState();
}

class _WorkspaceRouteObserver extends NavigatorObserver {
  final List<Route<dynamic>> stack = [];
  Route<dynamic>? get top => stack.isEmpty ? null : stack.last;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    stack.add(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    stack.remove(route);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    stack.remove(route);
  }

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    if (oldRoute == null) return;
    final index = stack.indexOf(oldRoute);
    if (index >= 0 && newRoute != null) stack[index] = newRoute;
  }
}

class _WorkspaceNavigatorState extends State<_WorkspaceNavigator> {
  final _navigator = GlobalKey<NavigatorState>();
  final _observer = _WorkspaceRouteObserver();
  final _heroController = MaterialApp.createMaterialHeroController();
  late final ValueNotifier<Widget> _root = ValueNotifier(widget.root);
  bool _canHandlePop = false;
  bool _drawerOpen = false;
  bool _switching = false;

  void drawerChanged(bool open) {
    if (_drawerOpen == open) return;
    setState(() => _drawerOpen = open);
    widget.onCanPopChanged?.call(_canHandlePop || open);
  }

  @override
  void didUpdateWidget(covariant _WorkspaceNavigator oldWidget) {
    super.didUpdateWidget(oldWidget);
    _root.value = widget.root;
  }

  @override
  void dispose() {
    _root.dispose();
    super.dispose();
  }

  bool _onNavigationNotification(NavigationNotification notification) {
    final next = notification.canHandlePop;
    if (_canHandlePop != next) {
      setState(() => _canHandlePop = next);
      widget.onCanPopChanged?.call(next || _drawerOpen);
    }
    return false;
  }

  /// Changing sidebar module must not silently discard a dirty form or pop a
  /// pending dialog. Normal read-only nested routes can be dismissed safely.
  Future<bool> returnToRoot() async {
    if (_switching) return false;
    _switching = true;
    try {
      final nav = _navigator.currentState;
      if (nav == null) return false;
      while (_observer.stack.length > 1) {
        final previous = _observer.top;
        if (previous is PopupRoute) return false;
        await nav.maybePop();
        if (!mounted || _observer.top == previous) return false;
      }
      return true;
    } finally {
      _switching = false;
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<Object?>(
        canPop: !_drawerOpen && !_canHandlePop,
        onPopInvokedWithResult: (didPop, result) {
          if (didPop) return;
          if (_drawerOpen) {
            widget.onCloseDrawer();
          } else if (_canHandlePop) {
            _navigator.currentState?.maybePop(result);
          }
        },
        child: NotificationListener<NavigationNotification>(
          onNotification: _onNavigationNotification,
          child: HeroControllerScope(
            controller: _heroController,
            child: Navigator(
              key: _navigator,
              observers: [_observer],
              onGenerateInitialRoutes: (_, __) => [
                MaterialPageRoute<void>(
                  settings: const RouteSettings(name: '/workspace'),
                  builder: (_) => ValueListenableBuilder<Widget>(
                    valueListenable: _root,
                    builder: (_, root, __) => root,
                  ),
                ),
              ],
              onGenerateRoute: (_) => null,
            ),
          ),
        ),
      );
}

/// Shared top navigation: Home keeps the scene palette; destination headers
/// keep neutral surfaces. Account actions are exclusively in the drawer/rail.
class _HomeNavigationBar extends StatefulWidget implements PreferredSizeWidget {
  final double viewportWidth;
  final String? title;
  final bool showSearch;
  final List<NavDestinationItem> destinations;
  final VoidCallback? onMenu;
  final ValueChanged<int> onNavigate;
  const _HomeNavigationBar({
    super.key,
    required this.viewportWidth,
    required this.title,
    required this.showSearch,
    required this.destinations,
    required this.onMenu,
    required this.onNavigate,
  });
  bool get desktop => EduFlowResponsive.usesDesktopRail(viewportWidth);
  // Desktop density is independent of window width: a large monitor does
  // not make the logo, header or pointer controls physically larger.
  double get barHeight => EduFlowResponsive.headerHeight(viewportWidth);
  @override
  Size get preferredSize => Size.fromHeight(barHeight);
  @override
  State<_HomeNavigationBar> createState() => _HomeNavigationBarState();
}

class _HomeNavigationBarState extends State<_HomeNavigationBar>
    with SingleTickerProviderStateMixin {
  final _searchKey = GlobalKey<RoundedExpandableSearchState>();
  final _overlay = OverlayPortalController();
  final _link = LayerLink();
  final _tapGroup = Object();
  final _controller = TextEditingController();
  late final AnimationController _popup = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 230),
    reverseDuration: const Duration(milliseconds: 190),
  )..addStatusListener((status) {
      if (status == AnimationStatus.dismissed && _closing && _overlay.isShowing)
        _overlay.hide();
    });
  bool _closing = false;
  bool _expanded = false;
  String _query = '';

  bool get _wide => widget.viewportWidth >= 650;
  bool _canOpen(int index) =>
      widget.destinations.contains(AppShell.destinations[index]);
  List<NavDestinationItem> get _matches => widget.destinations
      .where(
        (item) => '${item.title} ${item.section}'.toLowerCase().contains(
              _query.trim().toLowerCase(),
            ),
      )
      .toList();

  bool get _reduce =>
      MediaQuery.disableAnimationsOf(context) ||
      MediaQuery.accessibleNavigationOf(context);
  void _show() {
    if (!_expanded || _closing) return;
    if (!_overlay.isShowing) _overlay.show();
    if (_reduce) {
      _popup.value = 1;
    } else {
      _popup.forward();
    }
  }

  void _hide() {
    if (!_overlay.isShowing) return;
    _closing = true;
    if (_reduce || _popup.value == 0) {
      _popup.value = 0;
      if (_overlay.isShowing) _overlay.hide();
    } else {
      _popup.reverse();
    }
  }

  void _close() {
    _hide();
    _searchKey.currentState?.collapse();
  }

  void _select(int index) {
    _close();
    if (_canOpen(index)) widget.onNavigate(index);
  }

  @override
  void dispose() {
    _popup.dispose();
    _controller.dispose();
    super.dispose();
  }

  Widget _results(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final viewport = MediaQuery.of(context);
    final height = (viewport.size.height -
            viewport.viewInsets.bottom -
            widget.barHeight -
            viewport.padding.top -
            28)
        .clamp(100.0, 300.0)
        .toDouble();
    final matches = _matches;
    // Position from the actual rendered input, not an unrelated screen-width
    // estimate. During expansion the card tracks the field and clamps both
    // edges to viewport padding; closing reverses the same animation.
    return Positioned.fill(
      child: AnimatedBuilder(
        animation: _popup,
        builder: (context, _) {
          final anchor = _searchKey.currentContext?.findRenderObject();
          if (anchor is! RenderBox || !anchor.hasSize || !anchor.attached)
            return const SizedBox.shrink();
          // The authenticated workspace has its own Navigator/Overlay.
          // Convert the search anchor into THAT overlay's coordinates rather
          // than adding the desktop rail offset a second time.
          final overlayBox =
              Overlay.maybeOf(context)?.context.findRenderObject();
          if (overlayBox is! RenderBox ||
              !overlayBox.hasSize ||
              !overlayBox.attached) return const SizedBox.shrink();
          final bounds = overlayBox.size;
          if (bounds.width < 128) return const SizedBox.shrink();
          final field =
              overlayBox.globalToLocal(anchor.localToGlobal(Offset.zero)) &
                  anchor.size;
          // Use actual animated control width and clamp to workspace bounds.
          final width = field.width.clamp(0.0, bounds.width - 16).toDouble();
          if (width < 112) return const SizedBox.shrink();
          final left =
              field.left.clamp(8.0, bounds.width - width - 8).toDouble();
          final top = field.bottom + 6;
          final available =
              (bounds.height - viewport.viewInsets.bottom - top - 8)
                  .clamp(0.0, height)
                  .toDouble();
          if (available < 40) return const SizedBox.shrink();
          final opacity = Curves.easeOutCubic.transform(_popup.value);
          final panelHeight =
              (matches.isEmpty ? 86.0 : matches.length * 64.0 + 8)
                  .clamp(40.0, available)
                  .toDouble();
          return Stack(
            children: [
              Positioned(
                top: top,
                left: left,
                width: width,
                height: panelHeight,
                child: IgnorePointer(
                  ignoring: _closing,
                  child: Opacity(
                    opacity: opacity,
                    child: Transform.translate(
                      offset: Offset(0, -6 * (1 - opacity)),
                      child: TapRegion(
                        groupId: _tapGroup,
                        child: Material(
                          key: const ValueKey('home-search-header-popup'),
                          color: cs.surface,
                          elevation: 8,
                          shadowColor: cs.shadow.withValues(alpha: .35),
                          borderRadius: BorderRadius.circular(18),
                          clipBehavior: Clip.antiAlias,
                          child: matches.isEmpty
                              ? Center(
                                  child: Text(
                                    'No matching pages',
                                    style: TextStyle(color: cs.onSurface),
                                  ),
                                )
                              : ListView.builder(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 4,
                                  ),
                                  itemCount: matches.length,
                                  itemBuilder: (context, i) {
                                    final item = matches[i],
                                        index = AppShell.destinations.indexOf(
                                          matches[i],
                                        );
                                    return ListTile(
                                      key: ValueKey(
                                        'home-search-result-$index',
                                      ),
                                      dense: true,
                                      contentPadding:
                                          const EdgeInsets.symmetric(
                                        horizontal: 10,
                                      ),
                                      minLeadingWidth: 22,
                                      horizontalTitleGap: 9,
                                      leading: EduFlowIcon(
                                        item.icon,
                                        size: 22,
                                        color: cs.primary,
                                      ),
                                      title: Text(
                                        item.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: cs.onSurface,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      subtitle: Text(
                                        item.section,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: cs.onSurfaceVariant,
                                        ),
                                      ),
                                      onTap: () => _select(index),
                                    );
                                  },
                                ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _roundAction(
    BuildContext context, {
    required String tooltip,
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    final cs = Theme.of(context).colorScheme;
    final desktop = widget.desktop;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Center(
        child: SizedBox.square(
          dimension: EduFlowResponsive.headerControlExtent(
            widget.viewportWidth,
          ),
          child: Material(
            color: desktop
                ? cs.surfaceContainerLow
                : cs.surface.withValues(alpha: .74),
            shape: CircleBorder(
              side: BorderSide(
                color: cs.outlineVariant.withValues(alpha: desktop ? .9 : .62),
              ),
            ),
            child: IconButton(
              tooltip: tooltip,
              onPressed: onPressed,
              style: desktop
                  ? IconButton.styleFrom(
                      minimumSize: const Size(40, 40),
                      padding: EdgeInsets.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: const CircleBorder(),
                      hoverColor: cs.primary.withValues(alpha: .09),
                      focusColor: cs.primary.withValues(alpha: .14),
                    )
                  : null,
              icon: EduFlowIcon(icon, size: desktop ? 20 : 22),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final home = widget.title == null;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final cs = Theme.of(context).colorScheme;
    final foreground = home
        ? (dark ? const Color(0xFFE7F2FF) : const Color(0xFF163C67))
        : cs.onSurface;
    final wide = _wide;
    final desktop = widget.desktop;
    final searchVisible = _expanded;
    final search = Focus(
      onKeyEvent: (_, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.escape &&
            _overlay.isShowing) {
          _close();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: TapRegion(
        groupId: _tapGroup,
        onTapOutside: (_) {
          if (_overlay.isShowing) _close();
        },
        child: OverlayPortal(
          controller: _overlay,
          overlayChildBuilder: _results,
          child: CompositedTransformTarget(
            key: const ValueKey('home-search-field'),
            link: _link,
            child: RoundedExpandableSearch(
              key: _searchKey,
              controller: _controller,
              fieldKey: const ValueKey('home-search-input'),
              tooltip: 'Search pages',
              hintText: 'Search pages…',
              initiallyExpanded: false,
              animateExpansion: desktop,
              controlExtent: EduFlowResponsive.headerControlExtent(
                widget.viewportWidth,
              ),
              compactHeaderStyle: desktop,
              onChanged: (query) {
                setState(() => _query = query);
                _show();
              },
              onExpansionChanged: (expanded) {
                if (_expanded != expanded) setState(() => _expanded = expanded);
                if (expanded) {
                  _closing = false;
                } else {
                  _hide();
                }
              },
              onFocusChanged: (focused) {
                if (focused) _show();
              },
              onClosed: _hide,
              onSubmitted: (_) {
                if (_matches.length == 1)
                  _select(AppShell.destinations.indexOf(_matches.first));
              },
            ),
          ),
        ),
      ),
    );
    return AppBar(
      key: home
          ? const ValueKey('home-sky-navbar')
          : const ValueKey('route-navbar'),
      toolbarHeight: widget.barHeight,
      leadingWidth: desktop ? 0 : 56,
      // Desktop navigation lives in the permanent rail and its divider
      // toggle. Do not reserve a duplicate hamburger slot in the header.
      titleSpacing: desktop ? EduFlowResponsive.desktopContentGutter : 8,
      automaticallyImplyLeading: false,
      backgroundColor: home
          ? (dark ? const Color(0xFF172A44) : const Color(0xFFDCECF8))
          : cs.surface,
      foregroundColor: foreground,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      flexibleSpace: home
          ? DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: dark
                      ? const [
                          Color(0xFF203B59),
                          Color(0xFF172A44),
                          Color(0xFF203C5C),
                        ]
                      : const [
                          Color(0xFFEAF5FC),
                          Color(0xFFDCECF8),
                          Color(0xFFC5E2F9),
                        ],
                ),
              ),
            )
          : null,
      // Sidebar and bottom-nav destinations are top-level shell pages.
      // Hardware/browser back retains route history without a header chevron.
      leading: desktop
          ? null
          : _roundAction(
              context,
              tooltip: 'Open navigation menu',
              icon: Icons.menu_rounded,
              onPressed: widget.onMenu!,
            ),
      title: LayoutBuilder(
        builder: (context, constraints) {
          // The field gets its final geometry immediately; only the popup
          // entrance animates. This also fixes an anchor measured one frame
          // behind nested width animations.
          const duration = Duration.zero;
          final brandWidth = !widget.showSearch
              ? constraints.maxWidth
              : desktop
                  ? constraints.maxWidth.clamp(0.0, 244.0).toDouble()
                  : wide
                      ? constraints.maxWidth * .25
                      : (constraints.maxWidth - 56)
                          .clamp(0.0, constraints.maxWidth)
                          .toDouble();
          final brand = Row(
            children: [
              if (home) ...[
                EduFlowLogo(
                  size: desktop ? 30 : 28,
                  color: const Color(0xFF0962CB),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: Text(
                  widget.title ?? AppConstants.appName,
                  key: const ValueKey('shell-page-title'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: foreground,
                    fontSize: desktop ? (home ? 20 : 18) : (home ? 18 : 17),
                    fontWeight: FontWeight.w700,
                    letterSpacing: -.4,
                  ),
                ),
              ),
            ],
          );
          return Row(
            children: [
              AnimatedContainer(
                key: const ValueKey('header-brand-slot'),
                duration: duration,
                curve: Curves.easeInOutCubic,
                width: !wide && searchVisible ? 0 : brandWidth,
                height: widget.barHeight,
                clipBehavior: Clip.hardEdge,
                decoration: const BoxDecoration(),
                child: OverflowBox(
                  alignment: AlignmentDirectional.centerStart,
                  minWidth: brandWidth,
                  maxWidth: brandWidth,
                  child: AnimatedOpacity(
                    duration: duration,
                    opacity: !wide && searchVisible ? 0 : 1,
                    child: brand,
                  ),
                ),
              ),
              if (widget.showSearch && (wide || !searchVisible))
                const SizedBox(width: 8),
              if (widget.showSearch)
                Expanded(
                  key: const ValueKey('header-search-slot'),
                  child: AnimatedAlign(
                    duration: duration,
                    curve: Curves.easeInOutCubic,
                    alignment: !desktop && wide && _expanded
                        ? Alignment.center
                        : AlignmentDirectional.centerEnd,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: wide
                            ? (widget.viewportWidth * .31).clamp(
                                280.0,
                                desktop ? 420.0 : 540.0,
                              )
                            : widget.viewportWidth,
                      ),
                      child: EduFlowKeyboardAware(child: search),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
      actions: [
        if (_canOpen(10) && widget.title != AppShell.destinations[10].title)
          _roundAction(
            context,
            tooltip: 'Open notice board',
            icon: AppShell.destinations[10].icon,
            onPressed: () => _select(10),
          ),
        SizedBox(width: desktop ? 16 : 6),
      ],
    );
  }
}

class _FloatingBarScope extends InheritedWidget {
  final double inset;
  const _FloatingBarScope({required this.inset, required super.child});
  @override
  bool updateShouldNotify(_FloatingBarScope oldWidget) =>
      oldWidget.inset != inset;
}

/// One floating capsule with horizontally expanded active destination.
class _PhoneTabBar extends StatelessWidget {
  final int selectedIndex;
  final List<int> routes;
  final ValueChanged<int> onDestinationSelected;

  const _PhoneTabBar({
    required this.routes,
    required this.selectedIndex,
    required this.onDestinationSelected,
  });

  List<String> get labels =>
      routes.map((i) => AppShell.destinations[i].title).toList();
  List<IconData> get icons =>
      routes.map((i) => AppShell.destinations[i].icon).toList();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reduced = MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 5, 8, 8),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: DecoratedBox(
              key: const ValueKey('phone-tab-capsule'),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(34),
                boxShadow: [
                  BoxShadow(
                    color: dark
                        ? Colors.black.withValues(alpha: 0.36)
                        : const Color(0x2664748B),
                    blurRadius: 8,
                    spreadRadius: 0,
                    offset: const Offset(0, -2),
                  ),
                  BoxShadow(
                    color: dark
                        ? Colors.black.withValues(alpha: 0.28)
                        : const Color(0x2064748B),
                    blurRadius: 5,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(34),
                // A local opaque frosted-tone surface, rather than a live
                // backdrop blur of every scrolling frame underneath it.
                child: RepaintBoundary(
                  child: Material(
                    color: dark
                        ? const Color(0xFF263244)
                        : const Color(0xFFFCFDFE),
                    elevation: 0,
                    borderRadius: BorderRadius.circular(34),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final width = constraints.maxWidth;
                          final count = routes.length;
                          final hasActive = selectedIndex >= 0;
                          final inactiveWidth = width >= count * 48
                              ? (width / (count + 1.6))
                                  .clamp(48.0, 62.0)
                                  .toDouble()
                              : width / count;
                          final activeWidth =
                              (width - inactiveWidth * (count - 1))
                                  .clamp(inactiveWidth, 160.0)
                                  .toDouble();
                          final labelStyle = TextStyle(
                            fontFamily: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.fontFamily,
                            fontSize: width < 340 ? 10 : 11,
                            fontWeight: FontWeight.w700,
                            color: dark ? scheme.onSurface : scheme.primary,
                            height: 1.15,
                          );
                          final spacing = ((width -
                                      activeWidth -
                                      inactiveWidth * (count - 1)) /
                                  (count + 1))
                              .clamp(0.0, width)
                              .toDouble();
                          final position = spacing +
                              selectedIndex * (inactiveWidth + spacing);
                          return Semantics(
                            explicitChildNodes: true,
                            container: true,
                            child: Stack(
                              key: ValueKey((width, routes.length, hasActive)),
                              alignment: Alignment.centerLeft,
                              children: [
                                if (hasActive)
                                  _LiquidSelectionPill(
                                    trackWidth: width,
                                    start: position,
                                    restWidth: activeWidth,
                                    reduced: reduced,
                                    dark: dark,
                                    accent: scheme.primary,
                                  ),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceEvenly,
                                  children: List.generate(labels.length, (
                                    index,
                                  ) {
                                    final active = index == selectedIndex;
                                    final label = labels[index];
                                    // Only the selection pill animates its
                                    // geometry. Hit targets and labels update
                                    // immediately, without five width/opacity
                                    // animations and text measurements.
                                    return SizedBox(
                                      key: ValueKey('phone-tab-$label'),
                                      width:
                                          active ? activeWidth : inactiveWidth,
                                      height: 48,
                                      child: Semantics(
                                        key: ValueKey(
                                          'phone-tab-semantics-$label',
                                        ),
                                        selected: active,
                                        button: true,
                                        label: label,
                                        onTap: () =>
                                            onDestinationSelected(index),
                                        excludeSemantics: true,
                                        child: Tooltip(
                                          message: label,
                                          child: Material(
                                            type: MaterialType.transparency,
                                            child: InkWell(
                                              borderRadius:
                                                  BorderRadius.circular(28),
                                              onTap: () =>
                                                  onDestinationSelected(index),
                                              child: Row(
                                                mainAxisAlignment:
                                                    MainAxisAlignment.center,
                                                children: [
                                                  EduFlowIcon(
                                                    icons[index],
                                                    size: 20,
                                                    color: active
                                                        ? labelStyle.color
                                                        : (dark
                                                            ? const Color(
                                                                0xFFCBD5E1,
                                                              )
                                                            : scheme
                                                                .onSurfaceVariant),
                                                  ),
                                                  if (active &&
                                                      activeWidth >= 64) ...[
                                                    SizedBox(
                                                      width: activeWidth >= 100
                                                          ? 8
                                                          : 6,
                                                    ),
                                                    Flexible(
                                                      child: Text(
                                                        _displayLabel(
                                                          routes[index],
                                                          label,
                                                          activeWidth,
                                                          MediaQuery
                                                              .textScalerOf(
                                                            context,
                                                          ),
                                                        ),
                                                        style: labelStyle,
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  }),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _displayLabel(
    int route,
    String label,
    double width,
    TextScaler scaler,
  ) {
    if (width >= 115 && scaler.scale(11) <= 14) return label;
    return switch (route) {
      0 => 'Home',
      6 => 'Homework',
      7 => 'Exams',
      8 => 'Fees',
      10 => 'Notices',
      11 => 'Chat',
      13 => 'Staff Ops',
      14 => 'Services',
      15 => 'Platform',
      16 => 'Comms',
      20 => 'Invites',
      23 => 'Grades',
      24 => 'Reviews',
      25 => 'Transcripts',
      26 => 'Fixes',
      27 => 'Health',
      28 => 'Awards',
      _ => switch (label) {
          'Saved reports' => 'Reports',
          'Bells and rotation' => 'Bells',
          'Campus gate' => 'Gate',
          'Board result imports' => 'Imports',
          'Report cards' => 'Cards',
          'Campus operations' => 'Campus',
          'Two-factor sign-in' => '2FA',
          'Push notifications' => 'Push',
          _ => label,
        },
    };
  }
}

/// A single physics-driven glass pill. Its visual center follows a spring;
/// speed stretches the trailing edge (a visual-only state). Native tab widths
/// and callbacks remain independent, so routes never wait for animation.
class _LiquidSelectionPill extends StatefulWidget {
  final double trackWidth, start, restWidth;
  final bool reduced, dark;
  final Color accent;

  const _LiquidSelectionPill({
    required this.trackWidth,
    required this.start,
    required this.restWidth,
    required this.reduced,
    required this.dark,
    required this.accent,
  });

  double get center => start + restWidth / 2;

  @override
  State<_LiquidSelectionPill> createState() => _LiquidSelectionPillState();
}

class _LiquidSelectionPillState extends State<_LiquidSelectionPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _position;
  @override
  void initState() {
    super.initState();
    _position = AnimationController.unbounded(
      value: widget.center,
      vsync: this,
    );
  }

  @override
  void didUpdateWidget(covariant _LiquidSelectionPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.reduced) {
      _position.value = widget.center;
      return;
    }
    if (oldWidget.center != widget.center || oldWidget.reduced) {
      // Retarget from the live position and velocity, including interrupted
      // motion. ScrollSpringSimulation snaps exactly to its final value.
      _position.animateWith(
        ScrollSpringSimulation(
          const SpringDescription(mass: 1.0, stiffness: 270.0, damping: 23.0),
          _position.value,
          widget.center,
          _position.velocity.clamp(-1800.0, 1800.0).toDouble(),
          tolerance: const Tolerance(distance: .025, velocity: .12),
        ),
      );
    }
  }

  @override
  void dispose() {
    _position.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _position,
      builder: (context, _) {
        final settled = widget.reduced || !_position.isAnimating;
        final velocity = settled ? 0.0 : _position.velocity;
        final center = (settled ? widget.center : _position.value)
            .clamp(
              widget.restWidth / 2,
              widget.trackWidth - widget.restWidth / 2,
            )
            .toDouble();
        // Bound deformation in both directions: one capsule may travel across
        // intervening tabs, but cannot grow across the whole rail or overflow.
        final extension = (velocity.abs() * .025)
            .clamp(0.0, widget.restWidth * .26)
            .toDouble();
        final baseLeft = center - widget.restWidth / 2;
        final baseRight = center + widget.restWidth / 2;
        final left = (baseLeft - (velocity > 0 ? extension : extension * .12))
            .clamp(0.0, widget.trackWidth)
            .toDouble();
        final right = (baseRight + (velocity < 0 ? extension : extension * .12))
            .clamp(left, widget.trackWidth)
            .toDouble();
        final height = 48 - (extension * .14).clamp(0.0, 3.5);
        final base = widget.dark
            ? Color.alphaBlend(
                widget.accent.withValues(alpha: .25),
                const Color(0xFF263244),
              )
            : widget.accent.withValues(alpha: .13);
        return PositionedDirectional(
          start: left,
          top: (48 - height) / 2,
          width: right - left,
          height: height,
          child: IgnorePointer(
            child: DecoratedBox(
              key: const ValueKey('phone-tab-active-pill'),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color.lerp(base, Colors.white.withValues(alpha: .20), .12)!,
                    base,
                  ],
                ),
                border: Border.all(
                  color: widget.dark
                      ? Colors.white.withValues(alpha: .10)
                      : widget.accent.withValues(alpha: .08),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Unified, modern sidebar view used for Desktop/Tablet left rail and Mobile Drawer
class _SidebarView extends StatefulWidget {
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
  State<_SidebarView> createState() => _SidebarViewState();
}

class _SidebarViewState extends State<_SidebarView> {
  final _activeDestination = GlobalKey();
  void _revealActive() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final active = _activeDestination.currentContext;
      if (active == null || !active.mounted) return;
      // Desktop selections must not recenter the list on each click and
      // unnecessarily clip rows under the pinned institution header. Only
      // reveal an item when it falls outside the current viewport.
      if (!widget.isDrawer) {
        final scroll = Scrollable.maybeOf(active);
        if (widget.selectedIndex == 0 &&
            scroll?.position.hasContentDimensions == true) {
          scroll!.position.jumpTo(scroll.position.minScrollExtent);
        } else {
          Scrollable.ensureVisible(
            active,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
            duration: Duration.zero,
          );
          Scrollable.ensureVisible(
            active,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
            duration: Duration.zero,
          );
        }
      } else {
        Scrollable.ensureVisible(
          active,
          alignment: .42,
          duration: Duration.zero,
        );
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _revealActive();
  }

  @override
  void didUpdateWidget(covariant _SidebarView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.selectedIndex != oldWidget.selectedIndex ||
        widget.isCollapsed != oldWidget.isCollapsed) _revealActive();
  }

  @override
  Widget build(BuildContext context) {
    final isCollapsed = widget.isCollapsed;
    final selectedIndex = widget.selectedIndex;
    final onDestinationSelected = widget.onDestinationSelected;
    final onToggleCollapse = widget.onToggleCollapse;
    final isDrawer = widget.isDrawer;
    final desktop = EduFlowResponsive.usesDesktopRail(
      MediaQuery.sizeOf(context).width,
    );
    final visibleDestinations = widget.visibleDestinations;
    final auth = context.watch<AuthProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primaryColor = Theme.of(context).colorScheme.primary;

    // Group visible destinations by section
    final Map<String, List<NavDestinationItem>> groupedDestinations = {};
    for (final index in AppShell.sidebarOrder) {
      final item = AppShell.destinations[index];
      if (visibleDestinations.contains(item)) {
        groupedDestinations.putIfAbsent(item.section, () => []).add(item);
      }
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
                          child: EduFlowIcon(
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
                                EduFlowIcon(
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
                                  EduFlowIcon(
                                    Icons.check_rounded,
                                    size: 16,
                                    color: primaryColor,
                                  ),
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
                        horizontal: 10,
                        vertical: 2,
                      ),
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
                          icon: EduFlowIcon(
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
                                  EduFlowIcon(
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
            child: EduFlowThinScrollbar(
              builder: (context, controller) => SingleChildScrollView(
                controller: controller,
                primary: false,
                padding: EdgeInsets.symmetric(
                  vertical: desktop ? 6 : 12,
                  horizontal: isCollapsed ? 6 : (desktop ? 8 : 10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ...groupedDestinations.entries.map((entry) {
                      final sectionName = entry.key;
                      final items = entry.value;

                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (!isCollapsed)
                            Padding(
                              padding: EdgeInsets.fromLTRB(
                                12,
                                desktop ? 14 : 18,
                                10,
                                desktop ? 6 : 12,
                              ),
                              child: Semantics(
                                header: true,
                                child: Text(
                                  sectionName,
                                  key: ValueKey('sidebar-group-$sectionName'),
                                  style: TextStyle(
                                    fontSize: desktop ? 11 : 11.5,
                                    fontWeight: desktop
                                        ? FontWeight.w700
                                        : FontWeight.w600,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                                ),
                              ),
                            ),
                          ...items.map((item) {
                            final originalIndex = AppShell.destinations.indexOf(
                              item,
                            );
                            return KeyedSubtree(
                              key: selectedIndex == originalIndex
                                  ? _activeDestination
                                  : null,
                              child: _SidebarNavItem(
                                key: ValueKey(
                                  'sidebar-destination-$originalIndex',
                                ),
                                item: item,
                                isSelected: selectedIndex == originalIndex,
                                isCollapsed: isCollapsed,
                                primaryColor: primaryColor,
                                isDark: isDark,
                                onTap: () =>
                                    onDestinationSelected(originalIndex),
                              ),
                            );
                          }),
                        ],
                      );
                    }),
                  ],
                ),
              ),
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

  const _SidebarHeader({
    required this.isCollapsed,
    required this.isDrawer,
    required this.onToggleCollapse,
    required this.auth,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final desktop = EduFlowResponsive.usesDesktopRail(
      MediaQuery.sizeOf(context).width,
    );
    if (isCollapsed && desktop) {
      return const SizedBox(
        height: 60,
        child: Center(child: EduFlowLogo(size: 26)),
      );
    }
    if (isCollapsed) {
      return Container(
        height: desktop ? 58 : 68,
        padding: EdgeInsets.symmetric(vertical: desktop ? 5 : 8),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onToggleCollapse,
          child: Tooltip(
            message: 'Expand sidebar',
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  EduFlowLogo(size: desktop ? 24 : 28),
                  const SizedBox(height: 3),
                  EduFlowIcon(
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
      // The brand/campus text may occupy two scaled lines. Keep the usual
      // compact minimum, but allow the header to grow for larger text.
      constraints: BoxConstraints(minHeight: desktop ? 60 : 68),
      padding: desktop
          ? const EdgeInsetsDirectional.fromSTEB(12, 8, 24, 8)
          : const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      alignment: AlignmentDirectional.centerStart,
      child: Row(
        children: [
          EduFlowLogo(size: desktop ? 28 : 34),
          SizedBox(width: desktop ? 10 : 12),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  auth.org?.name ?? AppConstants.appName,
                  maxLines: desktop ? 2 : 1,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14.5,
                    letterSpacing: -0.2,
                    color: isDark ? Colors.white : const Color(0xFF111820),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 1),
                Text(
                  auth.currentCampus?.name ?? 'Main Campus',
                  maxLines: 1,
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
          if (isDrawer)
            IconButton(
              icon: const EduFlowIcon(Icons.close_rounded, size: 20),
              tooltip: 'Close menu',
              onPressed: () => Navigator.pop(context),
            )
          else if (onToggleCollapse != null)
            IconButton(
              icon: const EduFlowIcon(Icons.menu_open_rounded, size: 20),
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
    super.key,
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
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final selected = widget.isSelected;
    final collapsed = widget.isCollapsed;
    final scheme = Theme.of(context).colorScheme;
    final desktop = EduFlowResponsive.usesDesktopRail(
      MediaQuery.sizeOf(context).width,
    );
    final textColor = desktop
        ? scheme.onSurface
        : selected
            ? scheme.onSurface
            : scheme.onSurfaceVariant;
    final iconColor = selected ? widget.primaryColor : scheme.onSurfaceVariant;
    final radius = BorderRadius.circular(desktop ? 24 : (selected ? 24 : 12));
    final surface = widget.isDark ? scheme.surfaceContainerHigh : Colors.white;
    final duration = MediaQuery.disableAnimationsOf(context) ||
            MediaQuery.accessibleNavigationOf(context)
        ? Duration.zero
        : Duration(milliseconds: desktop ? 150 : 340);
    final item = Semantics(
      selected: selected,
      button: true,
      label: widget.item.title,
      excludeSemantics: true,
      onTap: widget.onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: AnimatedContainer(
          duration: duration,
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: selected
                ? Color.alphaBlend(
                    widget.primaryColor.withValues(alpha: .10),
                    surface,
                  )
                : _hovered
                    ? scheme.onSurface.withValues(alpha: 0.045)
                    : Colors.transparent,
            borderRadius: radius,
            boxShadow: !desktop && selected && !widget.isDark
                ? const [
                    BoxShadow(
                      color: Color(0x1464748B),
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ]
                : const [],
          ),
          child: Material(
            color: Colors.transparent,
            borderRadius: radius,
            child: InkWell(
              borderRadius: radius,
              onTap: widget.onTap,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: desktop ? 40 : 48),
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: collapsed ? 0 : 10,
                    vertical: desktop ? 6 : 8,
                  ),
                  child: collapsed
                      ? Center(
                          child: EduFlowIcon(
                            widget.item.icon,
                            size: 20,
                            color: iconColor,
                          ),
                        )
                      : Row(
                          children: [
                            EduFlowIcon(
                              widget.item.icon,
                              size: 19,
                              color: iconColor,
                            ),
                            SizedBox(width: desktop ? 10 : 12),
                            Expanded(
                              child: Text(
                                widget.item.title,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: selected
                                      ? FontWeight.w600
                                      : desktop
                                          ? FontWeight.w500
                                          : FontWeight.w400,
                                  color: textColor,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: 2, vertical: desktop ? 1 : 3),
      child:
          collapsed ? Tooltip(message: widget.item.title, child: item) : item,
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
    final desktop = EduFlowResponsive.usesDesktopRail(
      MediaQuery.sizeOf(context).width,
    );
    final user = auth.user;
    final fullName =
        user?.fullName.isNotEmpty == true ? user!.fullName : 'User';
    final roleName =
        user?.roleName.isNotEmpty == true ? user!.roleName : 'Faculty';
    final initial = fullName[0].toUpperCase();

    final avatar = Stack(
      children: [
        Container(
          width: desktop ? 32 : 36,
          height: desktop ? 32 : 36,
          decoration: BoxDecoration(
            color: AppConstants.darken(primaryColor, 0.08),
            shape: BoxShape.circle,
            boxShadow: desktop
                ? const []
                : [
                    BoxShadow(
                      color: const Color(0xFF64748B).withValues(alpha: 0.12),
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
      ],
    );

    if (isCollapsed) {
      Offset? themeMenuOrigin;
      final themeItemKey = GlobalKey();
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color:
                  isDark ? AppConstants.darkBorder : AppConstants.lightBorder,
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
                        color: isDark ? Colors.white : const Color(0xFF111820),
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
                // Menu dismissal occurs before onSelected. Remember the
                // actual menu item position, not the collapsed avatar.
                onTap: () => themeMenuOrigin ??= ThemeModeReveal.centerOf(
                  themeItemKey.currentContext,
                ),
                child: Listener(
                  key: themeItemKey,
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: (event) => themeMenuOrigin = event.position,
                  child: Row(
                    children: [
                      EduFlowIcon(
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
              ),
              if (!auth.hasPermission("settings.view"))
                PopupMenuItem(
                  value: 2,
                  child: const Row(
                    children: [
                      EduFlowIcon(Icons.lock_reset_outlined, size: 18),
                      SizedBox(width: 10),
                      Text('Change Password'),
                    ],
                  ),
                ),
              PopupMenuItem(
                value: 3,
                child: const Row(
                  children: [
                    EduFlowIcon(
                      Icons.logout_outlined,
                      size: 18,
                      color: Colors.red,
                    ),
                    SizedBox(width: 10),
                    Text('Logout', style: TextStyle(color: Colors.red)),
                  ],
                ),
              ),
            ],
            onSelected: (val) {
              if (val == 1) {
                ThemeModeReveal.runFrom(
                  context,
                  auth.toggleDarkMode,
                  globalPosition: themeMenuOrigin,
                );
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
      margin: EdgeInsets.all(desktop ? 8 : 10),
      padding: EdgeInsets.all(desktop ? 8 : 10),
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
                        color: isDark ? Colors.white : const Color(0xFF111820),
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
              const SizedBox(width: 4),
              Material(
                color: Theme.of(context).colorScheme.surface,
                shape: const CircleBorder(),
                child: ThemeRevealTrigger(
                  onActivate: auth.toggleDarkMode,
                  builder: (_, activate) => IconButton(
                    tooltip: isDark ? 'Light Mode' : 'Dark Mode',
                    onPressed: activate,
                    icon: EduFlowIcon(
                      isDark
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                      size: 20,
                    ),
                  ),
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
          if (!auth.hasPermission("settings.view"))
            _profileAction(
              context,
              icon: Icons.lock_reset_outlined,
              label: 'Change Password',
              onTap: () => showChangePassword(context),
            ),
          _profileAction(
            context,
            icon: Icons.logout_outlined,
            label: 'Logout',
            onTap: auth.logout,
            danger: true,
          ),
        ],
      ),
    );
  }

  Widget _profileAction(
    BuildContext context, {
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool danger = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final color = danger ? scheme.error : scheme.onSurfaceVariant;
    final desktop = EduFlowResponsive.usesDesktopRail(
      MediaQuery.sizeOf(context).width,
    );
    return SizedBox(
      width: double.infinity,
      child: TextButton.icon(
        onPressed: onTap,
        icon: EduFlowIcon(icon, size: 18),
        label: Text(label, maxLines: 2, overflow: TextOverflow.ellipsis),
        style: TextButton.styleFrom(
          foregroundColor: color,
          alignment: Alignment.centerLeft,
          minimumSize: Size(0, desktop ? 36 : 44),
          tapTargetSize: desktop ? MaterialTapTargetSize.shrinkWrap : null,
          padding: EdgeInsets.symmetric(
            horizontal: 8,
            vertical: desktop ? 4 : 6,
          ),
        ),
      ),
    );
  }
}
