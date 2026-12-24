import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:eduflow_app/widgets/academic_page.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Owner extends AuthProvider {
  @override
  bool get isAuthenticated => true;
  @override
  bool hasPermission(String name) => true;
}

void main() {
  testWidgets(
      'desktop child stack keeps rail and header, and survives live mobile resize',
      (t) async {
    final semantics = t.ensureSemantics();
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1920, 1080);
    addTearDown(t.view.reset);
    final s = GlobalKey<ScaffoldState>();
    var current = 1;
    await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
      create: (_) => _Owner(),
      child: MaterialApp(
          home: StatefulBuilder(
              builder: (_, set) => AppShell(
                    scaffoldKey: s,
                    selectedIndex: current,
                    onDrawerChanged: (_) {},
                    onDestinationSelected: (i) => set(() => current = i),
                    child: Builder(
                        builder: (context) => Center(
                                child: FilledButton(
                              onPressed: () => openAcademicPage<void>(
                                  context,
                                  (detail) => AcademicPage(
                                        title: 'Student detail',
                                        children: [
                                          const AcademicFact(
                                              'Class', 'Grade 1 A'),
                                          FilledButton(
                                              onPressed: () => openAcademicPage<
                                                      void>(
                                                  detail,
                                                  (_) => const AcademicPage(
                                                          title:
                                                              'Nested result',
                                                          children: [
                                                            AcademicFact(
                                                                'Score',
                                                                '86 / 100'),
                                                          ])),
                                              child: const Text('Open result')),
                                        ],
                                      )),
                              child: const Text('Open record'),
                            ))),
                  ))),
    ));
    await t.pumpAndSettle();
    final rail = find.byKey(const ValueKey('sidebar-destination-1'));
    final right = find.byKey(const ValueKey('desktop-content'));
    final railLeft = t.getRect(rail).left;
    final pane = t.getRect(right);
    expect(t.getRect(find.byType(AppBar)).left, closeTo(pane.left, 1));
    await t.tap(find.text('Open record'));
    await t.pumpAndSettle();
    expect(find.text('Student detail'), findsOneWidget);
    expect(rail.hitTestable(), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Students(?:,.*)?$')), findsWidgets);
    expect(t.getRect(rail).left, closeTo(railLeft, 1));
    expect(t.getRect(find.byType(AppBar)).left, closeTo(pane.left, 1));
    await t.tap(find.text('Open result'));
    await t.pumpAndSettle();
    expect(find.text('Nested result'), findsOneWidget);
    expect(rail.hitTestable(), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Students(?:,.*)?$')), findsWidgets);
    t.view.physicalSize = const Size(390, 844);
    await t.pumpAndSettle();
    expect(find.text('Nested result'), findsOneWidget);
    expect(rail, findsNothing);
    expect(t.getRect(find.byType(AppBar)).width, closeTo(390, 1));
    t.view.physicalSize = const Size(1920, 1080);
    await t.pumpAndSettle();
    expect(find.text('Nested result'), findsOneWidget);
    expect(rail.hitTestable(), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Students(?:,.*)?$')), findsWidgets);
    await t.tap(find.byType(EduFlowBackButton));
    await t.pumpAndSettle();
    expect(find.text('Student detail'), findsOneWidget);
    expect(rail.hitTestable(), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Students(?:,.*)?$')), findsWidgets);
    await t.tap(find.byKey(const ValueKey('sidebar-destination-2')));
    await t.pumpAndSettle();
    expect(current, 2);
    expect(find.text('Open record'), findsOneWidget);
    expect(find.text('Student detail'), findsNothing);
    expect(t.takeException(), isNull);
    semantics.dispose();
  });
}
