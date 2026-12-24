import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/screens/classes_screen.dart';
import 'package:eduflow_app/screens/class_detail_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/eduflow_paginator.dart';
import 'package:eduflow_app/widgets/eduflow_edit_guard.dart';
import 'package:eduflow_app/widgets/record_feedback_motion.dart';
import 'package:eduflow_app/widgets/rounded_expandable_search.dart';

class _ClassAuth extends AuthProvider {
  final bool manage;
  _ClassAuth(this.manage);
  @override
  bool hasPermission(String p) => manage && p == 'classes.manage';
}

http.Response _json(Object value) => http.Response(jsonEncode(value), 200,
    headers: {'content-type': 'application/json'});

void main() {
  testWidgets(
      'compact paginated read-only classes and actual detail route at 320',
      (t) async {
    t.view.physicalSize = const Size(320, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final records = List.generate(
        25,
        (i) => {
              'id': i + 1,
              'name': 'Class ${i + 1}',
              'section': 'A',
              'capacity': 30
            });
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
          create: (_) => _ClassAuth(false),
          child: const MaterialApp(home: ClassesScreen())));
      await t.pumpAndSettle();
      expect(find.byType(GridView), findsNothing);
      expect(t.getSize(find.byKey(const ValueKey('class:1'))).height,
          lessThan(104));
      expect(find.byTooltip('Class actions'), findsNothing);
      expect(find.byType(EduFlowPaginator), findsNothing);
      await t.scrollUntilVisible(find.byType(EduFlowPaginator), 300,
          scrollable: find.byType(Scrollable).last);
      await t.ensureVisible(find.byTooltip('Next page'));
      expect(
          t.widget<EduFlowPaginator>(find.byType(EduFlowPaginator)).totalItems,
          25);
      await t.tap(find.byTooltip('Next page'));
      await t.pumpAndSettle();
      expect(find.text('Class 21'), findsOneWidget);
      await t.enterText(
          find.descendant(
              of: find.byType(RoundedExpandableSearch),
              matching: find.byType(TextField)),
          'Class 5');
      await t.pumpAndSettle();
      final row = find.byKey(const ValueKey('class:5'));
      expect(row, findsOneWidget);
      expect(find.byType(EduFlowPaginator), findsNothing);
      await t.tap(row);
      await t.pumpAndSettle();
      expect(find.byType(ClassDetailScreen), findsOneWidget);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byTooltip('Edit class record'), findsNothing);
      expect(find.text('Class Details'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
        () => MockClient((r) async {
              if (r.url.path.endsWith('/classes')) return _json(records);
              if (r.url.path.contains('/classes/5/overview'))
                return _json({
                  'class_info': records[4],
                  'students': [],
                  'teachers': [],
                  'subjects': []
                });
              return _json([]);
            }));
  });
  testWidgets(
      'explicit edit bottom sheet prompts before losing draft, never PUT on discard',
      (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final record = {
      'id': 1,
      'name': 'Grade 10',
      'section': 'A',
      'capacity': 40
    };
    var puts = 0;
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
          create: (_) => _ClassAuth(true),
          child: const MaterialApp(home: ClassesScreen())));
      await t.pumpAndSettle();
      expect(find.byTooltip('Class actions'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('class:1')));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Edit class record'));
      await t.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      await t.enterText(
          find.widgetWithText(TextFormField, 'Class name *'), 'Draft name');
      // Flutter field onChanged marks the parent dirty on the next frame.
      // Rebuild PopScope before simulating a separate user tap.
      await t.pump();
      expect(t.widget<EduFlowDirtyGuard>(find.byType(EduFlowDirtyGuard)).dirty,
          true);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(find.text('Unsaved changes'), findsOneWidget);
      await t.tap(find.text('Keep editing'));
      await t.pumpAndSettle();
      expect(find.text('Draft name'), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      await t.tap(find.text('Discard changes'));
      await t.pumpAndSettle();
      expect(find.byType(ClassDetailScreen), findsOneWidget);
      expect(puts, 0);
      expect(t.takeException(), isNull);
    },
        () => MockClient((r) async {
              if (r.method == 'PUT') {
                puts++;
                return _json(record);
              }
              if (r.url.path.endsWith('/classes')) return _json([record]);
              if (r.url.path.contains('/classes/1/overview'))
                return _json({
                  'class_info': record,
                  'students': [],
                  'teachers': [],
                  'subjects': []
                });
              return _json([]);
            }));
  });
}
