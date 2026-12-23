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

Finder _tab(String label) => find.byKey(ValueKey('phone-tab-$label'));
bool _selected(WidgetTester tester, String label) =>
    tester
        .widget<Semantics>(find.byKey(ValueKey('phone-tab-semantics-$label')))
        .properties
        .selected ==
    true;

void main() {
  testWidgets('Faculty button opens original route 2', (tester) async {
    final taps = await _pumpShell(tester, selected: 0);
    await tester.tap(_tab('Faculty'));
    expect(taps, [2]);
  });

  testWidgets('Classes button opens original route 3', (tester) async {
    final taps = await _pumpShell(tester, selected: 0);
    await tester.tap(_tab('Classes'));
    expect(taps, [3]);
  });

  testWidgets('Home and Students buttons open screens 0 and 1', (tester) async {
    final taps = await _pumpShell(tester, selected: 3);
    await tester.tap(_tab('Dashboard'));
    await tester.tap(_tab('Students'));
    expect(taps, [0, 1]);
  });

  testWidgets('Faculty screen (2) highlights Faculty', (tester) async {
    await _pumpShell(tester, selected: 2);

    expect(_selected(tester, 'Faculty'), isTrue);
  });

  testWidgets('Attendance becomes the contextual fifth tab',
      (tester) async {
    await _pumpShell(tester, selected: 5);
    expect(find.byKey(const ValueKey('phone-tab-active-pill')), findsOneWidget);
    expect(_selected(tester, 'Attendance'), isTrue);
    expect(_tab('Timetable'), findsNothing);
  });

  testWidgets('menu button remains visible on non-home screens',
      (tester) async {
    await _pumpShell(tester, selected: 5);
    expect(find.byIcon(Icons.menu_rounded), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back_ios_new_rounded), findsNothing);
  });

  testWidgets('Timetable screen (4) highlights Timetable', (tester) async {
    await _pumpShell(tester, selected: 4);
    expect(_selected(tester, 'Timetable'), isTrue);
  });

  testWidgets('Menu opens the side menu and does not change screen',
      (tester) async {
    final taps = await _pumpShell(tester, selected: 0);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(taps, isEmpty);
    expect(find.byType(Drawer), findsOneWidget);
  });

  testWidgets('Back from the open side menu closes it without changing screen',
      (tester) async {
    final taps = await _pumpShell(tester, selected: 2);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(Drawer), findsNothing);
    expect(taps, isEmpty);
    expect(_selected(tester, 'Faculty'), isTrue);
  });
}
