import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/screens/exams_screen.dart';
import 'package:eduflow_app/widgets/eduflow_paginator.dart';
import 'package:eduflow_app/widgets/eduflow_scroll_fab.dart';

class Auth extends AuthProvider {
  @override
  bool hasPermission(String permission) => true;
}

void main() {
  testWidgets(
      'wide exam directory uses bounded three-column cards, pager and detail routes',
      (t) async {
    t.view.physicalSize = const Size(1440, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final data = List.generate(
        4,
        (i) => {
              'id': i + 1,
              'name': 'Exam ${i + 1}',
              'exam_type': 'formative',
              'start_date': '2026-12-23',
              'end_date': '2026-12-24',
              'is_published': false
            });
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
          create: (_) => Auth(),
          child: const MaterialApp(
              home: EduFlowScrollFabScope(child: ExamsScreen()))));
      await t.pumpAndSettle();
      final one = t.getRect(find.byKey(const ValueKey('exam-1')));
      final two = t.getRect(find.byKey(const ValueKey('exam-2')));
      final three = t.getRect(find.byKey(const ValueKey('exam-3')));
      final four = t.getRect(find.byKey(const ValueKey('exam-4')));
      expect(one.top, two.top);
      expect(two.top, three.top);
      expect(one.width, lessThan(400));
      expect(four.center.dx, closeTo(720, 16));
      expect(t.getRect(find.byType(EduFlowPaginator)).width,
          greaterThan(one.width));
      await t.tap(find.text('Exam 2'));
      await t.pumpAndSettle();
      expect(find.text('Examination details'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
        () => MockClient((_) async => http.Response(jsonEncode(data), 200,
            headers: {'content-type': 'application/json'})));
  });
  testWidgets(
      'exam pagination follows last record and does not stay pinned to nav',
      (t) async {
    t.view.physicalSize = const Size(320, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final data = List.generate(
        25,
        (i) => {
              'id': i + 1,
              'name': 'Exam ${i + 1}',
              'title': 'Exam ${i + 1}',
              'exam_name': 'Exam ${i + 1}',
              'exam_type': 'formative',
              'start_date': '2026-12-23',
              'end_date': '2026-12-24',
              'is_published': false
            });
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
          create: (_) => Auth(),
          child: const MaterialApp(
              home: EduFlowScrollFabScope(child: ExamsScreen()))));
      await t.pumpAndSettle();
      final footer = find.byType(EduFlowPaginator);
      expect(footer, findsNothing);
      final list = find.byType(ListView).last;
      final scroll =
          find.descendant(of: list, matching: find.byType(Scrollable));
      await t.scrollUntilVisible(footer, 300, scrollable: scroll);
      await t.ensureVisible(find.byTooltip('Next page'));
      await t.pumpAndSettle();
      expect(
          t.getRect(footer).top,
          greaterThanOrEqualTo(
              t.getRect(find.byKey(const ValueKey('exam-20'))).bottom));
      await t.tap(find.byTooltip('Next page'));
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('exam-21')), findsOneWidget);
      expect(t.takeException(), isNull);
    },
        () => MockClient((_) async => http.Response(jsonEncode(data), 200,
            headers: {'content-type': 'application/json'})));
  });
}
