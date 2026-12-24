import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _RestrictedAuth extends AuthProvider {
  @override
  bool get isAuthenticated => true;
  @override
  bool hasPermission(String permission) => const {
        'dashboard.view',
        'students.view',
        'attendance.view'
      }.contains(permission);
}

void main() {
  test(
      'sidebar follows school workflows and leaves settings last without changing routes',
      () {
    final order = AppShell.sidebarOrder;
    expect(AppShell.settingsNestedDestinations, {34, 35});
    expect(AppShell.destinations[34].title, 'Two-factor sign-in');
    expect(AppShell.destinations[35].title, 'Push notifications');
    expect(order.length, AppShell.destinations.length - 2);
    final visibleIds =
        Set<int>.from(List.generate(AppShell.destinations.length, (i) => i))
          ..removeAll(AppShell.settingsNestedDestinations);
    expect(order.toSet(), visibleIds);
    expect(AppShell.destinations[34].permission,
        AppShell.destinations[12].permission);
    expect(AppShell.destinations[35].permission,
        AppShell.destinations[12].permission);
    final items = order.map((i) => AppShell.destinations[i]).toList();
    expect(items.first.title, 'Dashboard');
    expect(items.last.title, 'Settings');
    expect(
        items
            .where((item) => item.section == 'Finance')
            .map((item) => item.title),
        ['Fees & Billing', 'Concessions', 'Accounting export']);
    expect(items.map((item) => item.section).toSet().toList(), [
      'Overview',
      'Academics',
      'Assessments',
      'Student services',
      'Campus life',
      'Campus operations',
      'Communication',
      'Finance',
      'Reports and compliance',
      'Administration',
      'Preferences',
    ]);
    expect(AppShell.bottomBarScreens, [0, 1, 2, 3, 4]);
  });

  for (final width in [320.0, 390.0, 430.0, 900.0, 1024.0, 1200.0]) {
    testWidgets('direct sidebar at ${width.toInt()}px', (tester) async {
      tester.view.physicalSize = Size(width, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final auth = _RestrictedAuth();
      final selected = ValueNotifier<int>(0);
      final key = GlobalKey<ScaffoldState>();
      final taps = <int>[];
      await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
        value: auth,
        child: MaterialApp(
          theme: width == 320
              ? ThemeData.dark(useMaterial3: true)
              : ThemeData.light(useMaterial3: true),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
                textScaler: TextScaler.linear(width == 320 ? 1.5 : 1)),
            child: child!,
          ),
          home: ValueListenableBuilder<int>(
            valueListenable: selected,
            builder: (_, index, __) => AppShell(
              selectedIndex: index,
              scaffoldKey: key,
              onDrawerChanged: (_) {},
              onDestinationSelected: (index) {
                taps.add(index);
                selected.value = index;
              },
              child: const SizedBox.shrink(),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      if (width < 900) {
        expect(
            find.byKey(const ValueKey('phone-tab-Dashboard')), findsOneWidget);
        expect(
            find.byKey(const ValueKey('phone-tab-Students')), findsOneWidget);
        expect(
            find.byKey(const ValueKey('phone-tab-Attendance')), findsOneWidget);
        expect(find.byKey(const ValueKey('phone-tab-Faculty')), findsNothing);
        expect(find.byKey(const ValueKey('phone-tab-Timetable')), findsNothing);
      }
      // Compact has a drawer; desktop has the same persistent rail on Home.
      if (width < 900) {
        await tester.tap(find.byTooltip('Open navigation menu'));
        await tester.pumpAndSettle();
      } else {
        expect(find.byTooltip('Collapse sidebar'), findsOneWidget);
      }
      final academics = find.byKey(const ValueKey('sidebar-group-Academics'));
      expect(academics, findsOneWidget);
      expect(
          find.byKey(const ValueKey('sidebar-group-Management')), findsNothing);
      final sidebarFaculty = find.descendant(
          of: find.byType(ListView), matching: find.text('Faculty'));
      expect(sidebarFaculty, findsNothing);
      final attendance = find.byKey(const ValueKey('sidebar-destination-5'));
      expect(attendance, findsOneWidget);
      expect(
          find.byKey(const ValueKey('sidebar-destination-1')), findsOneWidget);
      expect(find.text('Logout'), findsOneWidget);
      expect(find.byTooltip(width == 320 ? 'Light Mode' : 'Dark Mode'),
          findsOneWidget);
      expect(find.text('Change Password'), findsOneWidget);
      // No category click is needed to reveal destinations. Selecting one
      // closes the compact drawer or retains the desktop rail.
      await tester.tap(attendance);
      await tester.pumpAndSettle();
      expect(taps, [5]);
      if (width < 900) {
        expect(key.currentState!.isDrawerOpen, false);
        key.currentState!.openDrawer();
        await tester.pumpAndSettle();
        expect(attendance, findsOneWidget);
        // Outside click closes drawer, without choosing another destination.
        await tester.tapAt(Offset(width - 3, 425));
        await tester.pumpAndSettle();
        expect(key.currentState!.isDrawerOpen, false);
        expect(taps, [5]);
        key.currentState!.openDrawer();
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(key.currentState!.isDrawerOpen, false);
      } else {
        await tester.tap(find.byTooltip('Collapse sidebar'));
        await tester.pumpAndSettle();
        expect(academics, findsNothing);
        expect(find.byTooltip('Attendance'), findsOneWidget);
        await tester.tap(find.byTooltip('Expand sidebar'));
        await tester.pumpAndSettle();
        expect(attendance, findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      selected.dispose();
      auth.dispose();
    });
  }
}
