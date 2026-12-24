import 'dart:convert';

import 'package:eduflow_app/screens/teachers_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/eduflow_paginator.dart';
import 'package:eduflow_app/widgets/faculty_edit_form.dart';
import 'package:eduflow_app/widgets/faculty_form.dart';
import 'package:eduflow_app/widgets/faculty_weekly_timetable.dart';
import 'package:eduflow_app/widgets/rounded_expandable_search.dart';
import 'package:eduflow_app/widgets/student_form_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

class _ReadOnlyFacultyAuth extends AuthProvider {
  @override
  bool hasPermission(String permission) => false;
}

void _size(WidgetTester t, double width, {double height = 840}) {
  t.view.physicalSize = Size(width, height);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

void main() {
  const slots = [
    {
      'day_of_week': 0,
      'period_number': 1,
      'subject_name': 'Mathematics',
      'class_name': 'Class 8',
      'room_number': 'B2',
      'start_time': '09:00',
      'end_time': '09:45'
    },
    {'day_of_week': 0, 'period_number': 1, 'subject_name': 'Science'},
    {'day_of_week': 6, 'period_number': 3, 'subject_name': 'Music'},
    {
      'day_of_week': null,
      'period_number': 2,
      'subject_name': 'Unscheduled lesson'
    },
  ];
  for (final width in [320.0, 1024.0]) {
    testWidgets('actual weekly timetable axes and unknown data at $width',
        (t) async {
      _size(t, width);
      await t.pumpWidget(MaterialApp(
        theme: width == 320 ? ThemeData.dark() : ThemeData.light(),
        builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.4)),
            child: child!),
        home: const Scaffold(
            body: SingleChildScrollView(
                padding: EdgeInsets.all(12),
                child: FacultyWeeklyTimetable(slots: slots))),
      ));
      await t.pumpAndSettle();
      final table = t.widget<Table>(
          find.byKey(const ValueKey('faculty-weekly-timetable')));
      expect(table.children.length, 3); // header, P1, P3 only
      expect(table.children.every((row) => row.children.length == 8), isTrue);
      expect(find.text('P1'), findsOneWidget);
      expect(find.text('P3'), findsOneWidget);
      expect(find.text('P2'), findsNothing);
      expect(find.text('Mathematics'), findsOneWidget);
      expect(find.text('Science'), findsOneWidget);
      expect(find.text('Schedule details unavailable'), findsOneWidget);
      expect(find.text('Unscheduled lesson'), findsOneWidget);
      await t.ensureVisible(find.text('Music'));
      await t.pumpAndSettle();
      expect(find.text('Sun'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('directory filters before pagination and resets page', (t) async {
    _size(t, 320);
    final rows = List.generate(
        25,
        (i) => {
              'id': i + 1,
              'user_id': i + 100,
              'full_name': 'Faculty ${i + 1}',
              'employee_code': 'CODE-${i + 1}',
              'is_active': true,
            });
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
          create: (_) => _ReadOnlyFacultyAuth(),
          child: const MaterialApp(home: TeachersScreen())));
      await t.pumpAndSettle();
      final vertical = find
          .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down)
          .first;
      await t.scrollUntilVisible(find.byType(EduFlowPaginator), 300,
          scrollable: vertical);
      expect(find.text('1–20 of 25'), findsOneWidget);
      await t.ensureVisible(find.byTooltip('Next page'));
      await t.pumpAndSettle();
      expect(find.byTooltip('Next page').hitTestable(), findsOneWidget);
      await t.tap(find.byTooltip('Next page'));
      await t.pumpAndSettle();
      expect(find.text('Faculty 21'), findsOneWidget);
      expect(find.text('Faculty 1'), findsNothing);
      await t.scrollUntilVisible(find.byType(EduFlowPaginator), 250,
          scrollable: vertical);
      expect(find.text('21–25 of 25'), findsOneWidget);
      final paginator =
          t.widget<EduFlowPaginator>(find.byType(EduFlowPaginator));
      expect(paginator.page, 1);
      expect(paginator.pageSize, 20);
      paginator.onPageSizeChanged(10);
      await t.pumpAndSettle();
      expect(find.text('Faculty 1'), findsOneWidget);
      final search = find.descendant(
          of: find.byType(RoundedExpandableSearch),
          matching: find.byType(TextField));
      await t.enterText(search, 'CODE-25');
      await t.pumpAndSettle();
      expect(find.text('Faculty 25'), findsOneWidget);
      await t.scrollUntilVisible(find.byType(EduFlowPaginator), 200,
          scrollable: vertical);
      expect(find.text('1–1 of 1'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
        () => MockClient((req) async => http.Response(
            jsonEncode(req.url.path.endsWith('/teachers') ? rows : []), 200,
            headers: {'content-type': 'application/json'})));
  });

  for (final edit in [false, true]) {
    testWidgets(
        'faculty ${edit ? 'edit' : 'create'} dirty back and explicit cancel',
        (t) async {
      _size(t, 320);
      Map<String, dynamic>? result;
      await t.pumpWidget(MaterialApp(
          home: Builder(
              builder: (context) => Scaffold(
                  body: TextButton(
                      onPressed: () async {
                        result = edit
                            ? await showFacultyEditForm(context,
                                teacher: {'full_name': 'Original'})
                            : await showFacultyForm(context);
                      },
                      child: const Text('Open'))))));
      await t.tap(find.text('Open'));
      await t.pumpAndSettle();
      final field = find.descendant(
          of: find.byWidgetPredicate(
              (w) => w is StudentFormField && w.label == 'Full name'),
          matching: find.byType(TextFormField));
      await t.enterText(field, 'Changed');
      await t.pumpAndSettle();
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(find.text('Unsaved changes'), findsOneWidget);
      await t.tap(find.text('Keep editing'));
      await t.pumpAndSettle();
      expect(find.text('Changed'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Unsaved changes'), findsOneWidget);
      await t.tap(find.text('Discard changes'));
      await t.pumpAndSettle();
      expect(find.text('Open'), findsOneWidget);
      expect(result, isNull);
      expect(t.takeException(), isNull);
    });
  }
}
