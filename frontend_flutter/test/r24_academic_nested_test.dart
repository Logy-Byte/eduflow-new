import 'dart:convert';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/screens/assignments_screen.dart';
import 'package:eduflow_app/screens/exams_screen.dart';
import 'package:eduflow_app/screens/library_screen.dart';
import 'package:eduflow_app/screens/report_cards_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/eduflow_form_sheet.dart';
import 'package:eduflow_app/widgets/eduflow_paginator.dart';
import 'package:eduflow_app/widgets/module_directory_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

class _Auth extends AuthProvider {
  final bool manage;
  _Auth(this.manage);
  @override
  bool hasPermission(String permission) =>
      manage || permission.endsWith('.view');
}

Widget _host(Widget screen, bool manage, bool dark) =>
    ChangeNotifierProvider<AuthProvider>(
      create: (_) => _Auth(manage),
      child: MaterialApp(
        theme: dark ? AppConstants.darkTheme : AppConstants.lightTheme,
        home: screen,
      ),
    );

http.Response _json(Object body) => http.Response(jsonEncode(body), 200,
    headers: {'content-type': 'application/json'});

final _exam = {
  'id': 1,
  'name': 'Sample exam',
  'description': 'School exam details',
  'start_date': '2026-12-01',
  'end_date': '2026-12-03',
  'exam_type': 'unit',
  'is_published': false
};
final _assignment = {
  'id': 1,
  'title': 'Sample assignment',
  'description': 'Read pages 1–10',
  'max_marks': 20,
  'subject_name': 'Math',
  'class_name': 'Class 1',
  'class_id': 1,
  'subject_id': 1,
};
final _book = {
  'id': 1,
  'title': 'Sample book',
  'author': 'Example writer',
  'available_copies': 2,
  'total_copies': 3,
};

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

void main() {
  for (final manage in [true, false]) {
    for (final dark in [false, true]) {
      testWidgets(
          'academic mutations are explicit within nested detail manage=$manage dark=$dark',
          (t) async {
        t.view.physicalSize = const Size(320, 780);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final writes = <String>[];
        await http.runWithClient(() async {
          await t.pumpWidget(_host(const ExamsScreen(), manage, dark));
          await t.pumpAndSettle();
          await _tap(t, find.text('Sample exam'));
          expect(find.text('School exam details'), findsOneWidget);
          expect(find.byType(EduFlowFormSheet), findsNothing);
          expect(find.byTooltip('Edit exam record'),
              manage ? findsOneWidget : findsNothing);
          expect(find.byTooltip('Delete exam record'),
              manage ? findsOneWidget : findsNothing);
          if (manage) {
            await _tap(t, find.byTooltip('Edit exam record'));
            expect(find.text('Edit exam'), findsOneWidget);
          }
          await t.pumpWidget(const SizedBox());
          await t.pumpAndSettle();
          await t.pumpWidget(_host(const AssignmentsScreen(), manage, dark));
          await t.pumpAndSettle();
          await _tap(t, find.text('Sample assignment'));
          expect(find.text('Read pages 1–10'), findsOneWidget);
          expect(find.byType(EduFlowFormSheet), findsNothing);
          expect(find.byTooltip('Edit assignment record'),
              manage ? findsOneWidget : findsNothing);
          expect(find.byTooltip('Delete assignment record'),
              manage ? findsOneWidget : findsNothing);
          if (manage) {
            await _tap(t, find.byTooltip('Delete assignment record'));
            expect(find.text('Delete assignment?'), findsOneWidget);
            await _tap(t, find.text('Cancel'));
          }
          await t.pumpWidget(const SizedBox());
          await t.pumpAndSettle();
          await t.pumpWidget(_host(const LibraryScreen(), manage, dark));
          await t.pumpAndSettle();
          await _tap(t, find.text('Sample book'));
          expect(find.text('Book details'), findsOneWidget);
          expect(find.text('Issue this book'),
              manage ? findsOneWidget : findsNothing);
          expect(writes, isEmpty);
          expect(t.takeException(), isNull);
        },
            () => MockClient((r) async {
                  if (r.method != 'GET') writes.add(r.method);
                  final path = r.url.path;
                  if (path.endsWith('/library/books')) return _json([_book]);
                  if (path.endsWith('/exams')) return _json([_exam]);
                  if (path.endsWith('/assignments'))
                    return _json([_assignment]);
                  if (path.endsWith('/classes'))
                    return _json([
                      {'id': 1, 'name': 'Class 1'}
                    ]);
                  if (path.endsWith('/subjects'))
                    return _json([
                      {'id': 1, 'name': 'Math', 'class_id': 1}
                    ]);
                  return _json([]);
                }));
      });
    }
  }
  testWidgets(
      'report cards list 25 students and require explicit student and term',
      (t) async {
    t.view.physicalSize = const Size(320, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final calls = <String>[];
    final students = List.generate(
        25,
        (i) => {
              'id': i + 1,
              'full_name': 'Student ${i + 1}',
              'class_name': 'Grade 1'
            });
    final terms = List.generate(
        25,
        (i) => {
              'exam_id': i + 1,
              'name': 'Term ${i + 1}',
              'start_date': '2026-12-01'
            });
    await http.runWithClient(() async {
      await t.pumpWidget(_host(const ReportCardsScreen(), true, false));
      await t.pumpAndSettle();
      expect(
          calls.where((p) => p.contains('/report-cards/students/')), isEmpty);
      expect(find.text('25 students'), findsOneWidget);
      var scroll = find.descendant(
          of: find.byType(ListView).last, matching: find.byType(Scrollable));
      await t.scrollUntilVisible(find.byType(EduFlowPaginator), 400,
          scrollable: scroll);
      await _tap(t, find.byTooltip('Next page'));
      await _tap(t, find.text('Student 21'));
      expect(calls.where((p) => p.contains('/report-cards/students/21')),
          isNotEmpty);
      expect(calls.where((p) => p.contains('/data')), isEmpty);
      expect(find.text('25 report cards'), findsOneWidget);
      scroll = find.descendant(
          of: find.byType(ListView).last, matching: find.byType(Scrollable));
      await t.scrollUntilVisible(find.byType(EduFlowPaginator), 400,
          scrollable: scroll);
      await _tap(t, find.byTooltip('Next page'));
      await _tap(t, find.text('Term 21'));
      expect(find.text('Example Academy'), findsOneWidget);
      expect(find.text('Mathematics'), findsOneWidget);
      expect(find.text('Download PDF'), findsOneWidget);
      expect(find.byType(ModuleDirectoryRow), findsNothing);
      expect(calls.any((p) => p.contains('/21/data?exam_id=21')), isTrue);
      expect(t.takeException(), isNull);
    },
        () => MockClient((r) async {
              final path = r.url.path;
              calls.add(r.url.toString());
              if (path.endsWith('/data'))
                return _json({
                  'school': {'name': 'Example Academy'},
                  'student': {'name': 'Student 21', 'class_name': 'Grade 1'},
                  'exam': {'name': 'Term 21'},
                  'subjects': [
                    {
                      'subject': 'Mathematics',
                      'marks_obtained': 90,
                      'max_marks': 100,
                      'grade_letter': 'A',
                      'passed': true
                    }
                  ],
                  'total_obtained': 90,
                  'total_max': 100,
                  'result': 'pass',
                  'percentage': 90,
                });
              if (path.endsWith('/report-cards/students/21'))
                return _json({'terms': terms});
              if (path.endsWith('/students')) return _json(students);
              return _json([]);
            }));
  });
}
