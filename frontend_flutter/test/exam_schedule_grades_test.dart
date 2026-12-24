import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eduflow_app/widgets/exam_schedule_grades.dart';

// Plain maps shaped like the API lists. No server, nothing saved.
final _classes = [
  {'id': 1, 'name': 'C', 'section': 'S'}
];
final _subjects = [
  {'id': 5, 'name': 'Maths', 'class_id': 1}
];

Future<void> _host(
    WidgetTester tester, Future<void> Function(BuildContext) go) async {
  tester.view.physicalSize = const Size(600, 1100);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
            child: ElevatedButton(
                onPressed: () => go(context), child: const Text('open'))),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('schedules dialog shows papers and offers Add only with manage',
      (tester) async {
    await _host(tester, (c) async {
      await showSchedulesDialog(c,
          examName: 'E',
          schedules: [
            {
              'id': 9,
              'class_id': 1,
              'subject_id': 5,
              'exam_date': '2030-03-01',
              'start_time': '09:00',
              'end_time': '12:00',
              'max_marks': 100.0,
              'passing_marks': 35.0
            }
          ],
          classes: _classes,
          subjects: _subjects,
          canManage: false,
          canGrade: true);
    });
    expect(find.text('Maths'), findsOneWidget);
    expect(find.text('Grades'), findsNothing);
    expect(find.text('Add paper'), findsNothing);
    await tester.tap(find.text('Maths'));
    await tester.pumpAndSettle();
    expect(find.text('Grades'), findsOneWidget);
    expect(find.text('Passing marks'), findsOneWidget);
  });

  testWidgets('grades button hidden without exams.grade', (tester) async {
    await _host(tester, (c) async {
      await showSchedulesDialog(c,
          examName: 'E',
          schedules: [
            {
              'id': 9,
              'class_id': 1,
              'subject_id': 5,
              'exam_date': '2030-03-01',
              'start_time': '09:00',
              'end_time': '12:00',
              'max_marks': 100.0,
              'passing_marks': 35.0
            }
          ],
          classes: _classes,
          subjects: _subjects,
          canManage: true,
          canGrade: false);
    });
    expect(find.text('Add paper'), findsOneWidget);
    await tester.tap(find.text('Maths'));
    await tester.pumpAndSettle();
    expect(find.text('Grades'), findsNothing);
  });

  testWidgets('empty schedule form is refused', (tester) async {
    Map<String, dynamic>? result;
    var closed = false;
    await _host(tester, (c) async {
      result = await showScheduleForm(c,
          classes: _classes, subjects: _subjects, today: DateTime(2030, 1, 1));
      closed = true;
    });
    final add = find.widgetWithText(FilledButton, 'Add');
    expect(tester.widget<FilledButton>(add).onPressed, isNull);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(closed, isFalse);
    expect(result, isNull);
  });

  testWidgets('passing marks above maximum are refused', (tester) async {
    await _host(tester, (c) async {
      await showScheduleForm(c,
          classes: _classes, subjects: _subjects, today: DateTime(2030, 1, 1));
    });
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Maximum marks *'), '50');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Passing marks *'), '60');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text('Cannot be above the maximum'), findsOneWidget);
  });

  final students = [
    {'id': 1, 'full_name': 'Stu One'},
    {'id': 2, 'full_name': 'Stu Two'},
  ];

  testWidgets('marks above the maximum are refused', (tester) async {
    await _host(tester, (c) async {
      await showGradeEntry(c,
          title: 'G', maxMarks: 50, students: students, existing: []);
    });
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Marks').first, '51');
    await tester.tap(find.widgetWithText(FilledButton, 'Save marks'));
    await tester.pumpAndSettle();
    expect(find.text('0 to 50.0'), findsOneWidget);
  });

  testWidgets('the grade is derived from the mark; empty rows are skipped',
      (tester) async {
    List<Map<String, dynamic>>? result;
    await _host(tester, (c) async {
      result = await showGradeEntry(c,
          title: 'G', maxMarks: 100, students: students, existing: []);
    });
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Marks').first, '72.5');
    await tester.pumpAndSettle();
    expect(find.text('B+'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Save marks'));
    await tester.pumpAndSettle();
    expect(result, [
      {'student_id': 1, 'marks_obtained': 72.5, 'grade_letter': 'B+'}
    ]);
  });

  testWidgets('invalid mark clears stale grade and disables Save marks',
      (tester) async {
    await _host(tester, (c) async {
      await showGradeEntry(c,
          title: 'G', maxMarks: 100, students: students, existing: []);
    });
    final marks = find.widgetWithText(TextFormField, 'Marks').first;
    await tester.enterText(marks, '95');
    await tester.pumpAndSettle();
    expect(find.text('A+'), findsOneWidget);
    await tester.enterText(marks, '101');
    await tester.pumpAndSettle();
    expect(find.text('A+'), findsNothing);
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Save marks'))
            .onPressed,
        isNull);
    await tester.enterText(marks, '100');
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Save marks'))
            .onPressed,
        isNotNull);
  });

  testWidgets('existing marks are shown for editing', (tester) async {
    await _host(tester, (c) async {
      await showGradeEntry(c,
          title: 'G',
          maxMarks: 100,
          students: students,
          existing: [
            {'student_id': 2, 'marks_obtained': 40.0, 'grade_letter': 'C'}
          ]);
    });
    expect(find.widgetWithText(TextFormField, '40.0'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'C'), findsOneWidget);
  });
}
