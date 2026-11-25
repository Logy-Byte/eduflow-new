import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';

// These tests only check the phone bottom bar. They call no API and use no
// stored records: the shell is built around an empty placeholder screen.
Future<List<int>> _pumpShell(WidgetTester tester,
    {required int selected}) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  final taps = <int>[];
  await tester.pumpWidget(
    ChangeNotifierProvider<AuthProvider>(
      create: (_) => AuthProvider(),
      child: MaterialApp(
        home: AppShell(
          selectedIndex: selected,
          onDestinationSelected: taps.add,
          scaffoldKey: GlobalKey<ScaffoldState>(),
          onDrawerChanged: (_) {},
          child: const SizedBox.shrink(),
        ),
      ),
    ),
  );
  return taps;
}

NavigationBar _bar(WidgetTester tester) =>
    tester.widget<NavigationBar>(find.byType(NavigationBar));

void main() {
  testWidgets(
      'Attendance button opens the Attendance screen (5), not Faculty (2)',
      (tester) async {
    final taps = await _pumpShell(tester, selected: 0);
    await tester.tap(find.text('Attendance'));
    expect(taps, [5]);
  });

  testWidgets('Homework button opens the Homework screen (6), not Classes (3)',
      (tester) async {
    final taps = await _pumpShell(tester, selected: 0);
    await tester.tap(find.text('Homework'));
    expect(taps, [6]);
  });

  testWidgets('Home and Students buttons open screens 0 and 1', (tester) async {
    final taps = await _pumpShell(tester, selected: 3);
    await tester.tap(find.text('Home'));
    await tester.tap(find.text('Students'));
    expect(taps, [0, 1]);
  });

  testWidgets('Faculty screen (2) does not highlight Attendance',
      (tester) async {
    await _pumpShell(tester, selected: 2);
    // Index 4 is "More": the screen is not on the bar.
    expect(_bar(tester).selectedIndex, 4);
  });

  testWidgets('Attendance screen (5) highlights the Attendance button',
      (tester) async {
    await _pumpShell(tester, selected: 5);
    expect(_bar(tester).selectedIndex, 2);
  });

  testWidgets('menu button remains visible on non-home screens',
      (tester) async {
    await _pumpShell(tester, selected: 5);
    expect(find.byIcon(Icons.menu_rounded), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back_ios_new_rounded), findsNothing);
  });

  testWidgets('Homework screen (6) highlights the Homework button',
      (tester) async {
    await _pumpShell(tester, selected: 6);
    expect(_bar(tester).selectedIndex, 3);
  });

  testWidgets('More opens the side menu and does not change screen',
      (tester) async {
    final taps = await _pumpShell(tester, selected: 0);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(taps, isEmpty);
    expect(find.byType(Drawer), findsOneWidget);
  });

  testWidgets('Back from the open side menu closes it without changing screen',
      (tester) async {
    final taps = await _pumpShell(tester, selected: 2);
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsNothing);
    expect(taps, isEmpty);
    expect(_bar(tester).selectedIndex, 4);
  });
}
