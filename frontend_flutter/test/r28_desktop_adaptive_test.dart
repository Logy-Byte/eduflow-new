import 'dart:convert';

import 'package:eduflow_app/screens/board_import_screen.dart';
import 'package:eduflow_app/screens/students_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:eduflow_app/widgets/eduflow_form_sheet.dart';
import 'package:eduflow_app/widgets/eduflow_module_scaffold.dart';
import 'package:eduflow_app/widgets/eduflow_paginator.dart';
import 'package:eduflow_app/widgets/eduflow_ui_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

class _Auth extends AuthProvider {
  @override
  bool hasPermission(String _) => true;
}

http.Response _json(Object? value) => http.Response(jsonEncode(value), 200,
    headers: {'content-type': 'application/json'});

void _size(WidgetTester t, double width, [double height = 800]) {
  t.view.physicalSize = Size(width, height);
  t.view.devicePixelRatio = 1;
}

void main() {
  testWidgets(
      'manual-page directories share desktop rows without grouping headers or footer',
      (t) async {
    _size(t, 1280, 800);
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: EduFlowAdaptiveDirectoryList(
      itemCount: 3,
      header: const [Text('Header')],
      footer: const Text('Footer'),
      itemBuilder: (_, i) => SizedBox(height: 60, child: Text('Record $i')),
    ))));
    await t.pumpAndSettle();
    final a = find.text('Record 0');
    final b = find.text('Record 1');
    expect(t.getTopLeft(a).dy, t.getTopLeft(b).dy);
    expect(t.getTopLeft(b).dx - t.getTopLeft(a).dx, greaterThan(340));
    expect(t.getTopLeft(find.text('Record 2')).dy, t.getTopLeft(a).dy);
    expect(t.getTopLeft(find.text('Footer')).dy,
        greaterThan(t.getBottomLeft(find.text('Record 2')).dy));
    _size(t, 390, 800);
    await t.pumpAndSettle();
    expect(t.getTopLeft(b).dx, t.getTopLeft(a).dx);
    expect(t.getTopLeft(b).dy, greaterThan(t.getTopLeft(a).dy));
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'desktop paginator range aligns left, navigation right and direct jump works',
      (t) async {
    _size(t, 1280);
    addTearDown(t.view.reset);
    var page = 0;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Center(
                child: SizedBox(
      width: 880,
      child: StatefulBuilder(
          builder: (_, set) => EduFlowPaginator(
                totalItems: 480,
                page: page,
                pageSize: 20,
                onPageChanged: (p) => set(() => page = p),
                onPageSizeChanged: (_) {},
              )),
    )))));
    await t.pumpAndSettle();
    final range = find.byKey(const ValueKey('pagination-range'));
    final nav = find.byKey(const ValueKey('pagination-navigation'));
    expect(t.getTopLeft(nav).dx - t.getTopLeft(range).dx, greaterThan(400));
    expect(t.getTopLeft(nav).dy, closeTo(t.getTopLeft(range).dy, 25));
    await t.tap(find.byKey(const ValueKey('pagination-open-jump')));
    await t.pumpAndSettle();
    final pageInput = find.byKey(const ValueKey('pagination-page-input'));
    expect(t.getRect(find.byKey(const ValueKey('eduflow-form-surface'))).width,
        lessThanOrEqualTo(400));
    expect(t.widget<TextField>(pageInput).focusNode?.hasFocus, isTrue);
    await t.enterText(pageInput, '25');
    await t.pumpAndSettle();
    expect(
        t
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Go'))
            .onPressed,
        isNull);
    await t.enterText(pageInput, '24');
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'Go'));
    await t.pumpAndSettle();
    expect(page, 23);
    expect(find.byKey(const ValueKey('pagination-page-input')), findsNothing);
    expect(t.testTextInput.isVisible, isFalse);
    expect(find.text('Page 24 / 24'), findsOneWidget);
    expect(
        t
            .widget<IconButton>(find.byWidgetPredicate(
                (w) => w is IconButton && w.tooltip == 'Next page'))
            .onPressed,
        isNull);
    await t.tap(find.byTooltip('Previous page'));
    await t.pumpAndSettle();
    expect(page, 22);
    expect(t.takeException(), isNull);
  });

  for (final width in [320.0, 640.0, 1280.0, 1920.0]) {
    testWidgets('modal at ${width.toInt()}px is bounded and correctly anchored',
        (t) async {
      _size(t, width);
      addTearDown(t.view.reset);
      int? saved;
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Builder(
        builder: (ctx) => TextButton(
          onPressed: () async {
            saved = await showEduFlowForm<int>(
              context: ctx,
              builder: (c) => EduFlowFormSheet(
                title: 'Test edit dialog',
                body: const TextField(key: ValueKey('form-input')),
                actions: [
                  FilledButton(
                      onPressed: () => Navigator.pop(c, 42),
                      child: const Text('Save')),
                ],
              ),
            );
          },
          child: const Text('Open'),
        ),
      ))));
      await t.tap(find.text('Open'));
      await t.pumpAndSettle();
      final rect =
          t.getRect(find.byKey(const ValueKey('eduflow-form-surface')));
      expect(rect.center.dx, closeTo(width / 2, 0.1));
      if (width >= eduFlowDesktopDialogBreakpoint) {
        expect(rect.center.dy, closeTo(400, 0.1));
        expect(rect.width, lessThanOrEqualTo(eduFlowDesktopDialogMaxWidth));
        expect(find.byType(BottomSheet), findsNothing);
        expect(find.byKey(const ValueKey('eduflow-centered-modal')),
            findsOneWidget);
      } else {
        expect(find.byType(BottomSheet), findsOneWidget);
        expect(rect.bottom, closeTo(800, 0.1));
      }
      // Guarded create/edit forms cannot discard data on a scrim tap.
      await t.tapAt(const Offset(4, 60));
      await t.pumpAndSettle();
      expect(find.text('Test edit dialog'), findsOneWidget);
      await t.enterText(find.byKey(const ValueKey('form-input')), 'Draft');
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(saved, 42);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('board result card stays at readable width and opens centered',
      (t) async {
    _size(t, 1600);
    addTearDown(t.view.reset);
    await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
        create: (_) => _Auth(),
        child: const MaterialApp(home: BoardImportScreen())));
    await t.pumpAndSettle();
    final card = t.getRect(find.byType(EduFlowModuleCard).first);
    expect(card.width, lessThanOrEqualTo(720));
    expect(card.center.dx, closeTo(800, 1));
    await t.tap(find.text('Choose a result sheet'));
    await t.pumpAndSettle();
    final rect = t.getRect(find.byKey(const ValueKey('eduflow-form-surface')));
    expect(rect.center.dx, closeTo(800, 0.1));
    expect(rect.center.dy, closeTo(400, 0.1));
    expect(rect.width, lessThanOrEqualTo(640));
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'student directory cards share a row and reorganize without reloading',
      (t) async {
    _size(t, 1280);
    addTearDown(t.view.reset);
    var listFetches = 0;
    final students = List.generate(
        24,
        (i) => {
              'id': i + 1,
              'full_name': 'Sample student ${i + 1}',
              'roll_number': 'QA-${i + 1}',
              'class_name': 'Grade 1 A',
              'status': 'active',
              'class_id': 1,
            });
    final scaffoldKey = GlobalKey<ScaffoldState>();
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
        create: (_) => _Auth(),
        child: MaterialApp(
            home: AppShell(
          selectedIndex: 1,
          onDestinationSelected: (_) {},
          scaffoldKey: scaffoldKey,
          onDrawerChanged: (_) {},
          child: const StudentsScreen(),
        )),
      ));
      await t.pumpAndSettle();
      final first = find.text('Sample student 1');
      final second = find.text('Sample student 2');
      expect(first, findsOneWidget);
      expect(second, findsOneWidget);
      expect(find.text('Bulk import'), findsOneWidget);
      final wing = find.byKey(const ValueKey('student-wing-filter'));
      final classFilter = find.byKey(const ValueKey('student-class-filter'));
      expect(t.getRect(wing).width, lessThanOrEqualTo(230));
      expect(t.getRect(classFilter).width, lessThanOrEqualTo(285));
      final firstDesktop = t.getRect(first);
      final secondDesktop = t.getRect(second);
      expect(firstDesktop.top, closeTo(secondDesktop.top, 1));
      expect(secondDesktop.left - firstDesktop.left, greaterThan(300));
      final firstCard =
          find.ancestor(of: first, matching: find.byType(EduFlowCard)).first;
      expect(t.getRect(firstCard).width, lessThan(580));
      // Navigate to page two before resizing; the actual screen state should
      // remain alive through a shell breakpoint change.
      final next = find.byTooltip('Next page');
      expect(next.hitTestable(), findsNothing,
          reason: 'pagination belongs after the directory rows, never above');

      await t.scrollUntilVisible(next, 200,
          scrollable: find
              .descendant(
                  of: find.byType(StudentsScreen),
                  matching: find.byType(Scrollable))
              .last);
      await t.ensureVisible(next);
      await t.pumpAndSettle();
      expect(next.hitTestable(), findsOneWidget);
      final footer = find.byKey(const ValueKey('pagination-bar'));
      final nav = find.byKey(const ValueKey('pagination-navigation'));
      expect(t.getRect(nav).right, closeTo(t.getRect(footer).right, 1));
      await t.tap(next);
      await t.pumpAndSettle();
      expect(find.text('Sample student 21'), findsOneWidget);
      final fetched = listFetches;
      _size(t, 390, 844);
      await t.pumpAndSettle();
      expect(find.text('All wings'), findsOneWidget);
      expect(find.text('Bulk import'), findsNothing);
      final a = t.getRect(find.text('Sample student 21'));
      final b = t.getRect(find.text('Sample student 22'));
      expect(a.left, closeTo(b.left, 1));
      expect(b.top, greaterThan(a.bottom));
      expect(listFetches, fetched);
      expect(t.takeException(), isNull);
    },
        () => MockClient((req) async {
              if (req.url.path.endsWith('/students')) {
                listFetches++;
                return _json(students);
              }
              if (req.url.path.endsWith('/classes')) {
                return _json([
                  {'id': 1, 'name': 'Grade 1 A'}
                ]);
              }
              return _json([]);
            }));
  });
}
