import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eduflow_app/widgets/submissions_grading.dart';

// Plain maps shaped like the API lists. No server, nothing saved.
Future<void> _host(
    WidgetTester tester, Future<void> Function(BuildContext) go) async {
  tester.view.physicalSize = const Size(600, 1000);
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
  final subs = [
    {
      'id': 1,
      'student_name': 'Ann',
      'roll_number': '3',
      'content': 'answer',
      'marks_awarded': null,
      'feedback': null
    },
    {
      'id': 2,
      'student_name': 'Bob',
      'roll_number': null,
      'content': '',
      'marks_awarded': 8.0,
      'feedback': 'ok'
    },
  ];

  testWidgets('shows who submitted and grading state', (tester) async {
    await _host(tester, (c) async {
      await showSubmissionsDialog(c,
          title: 'T', maxMarks: 10, submissions: subs, canGrade: true);
    });
    expect(find.textContaining('Ann (3)'), findsOneWidget);
    expect(find.textContaining('Not graded'), findsOneWidget);
    expect(find.textContaining('Graded: 8.0 of 10.0'), findsOneWidget);
    expect(find.text('Grade'), findsNothing);
    await tester.tap(find.text('Ann (3)'));
    await tester.pumpAndSettle();
    expect(find.text('Grade'), findsOneWidget);
    expect(find.text('answer'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bob'));
    await tester.pumpAndSettle();
    expect(find.text('Change grade'), findsOneWidget);
  });

  testWidgets('no grade buttons without the grade permission', (tester) async {
    await _host(tester, (c) async {
      await showSubmissionsDialog(c,
          title: 'T', maxMarks: 10, submissions: subs, canGrade: false);
    });
    expect(find.text('Grade'), findsNothing);
    expect(find.text('Change grade'), findsNothing);
  });

  testWidgets('empty list says no one has submitted', (tester) async {
    await _host(tester, (c) async {
      await showSubmissionsDialog(c,
          title: 'T', maxMarks: 10, submissions: [], canGrade: true);
    });
    expect(find.text('No one has submitted yet.'), findsOneWidget);
  });

  testWidgets('choosing Grade returns that submission', (tester) async {
    Map<String, dynamic>? picked;
    await _host(tester, (c) async {
      picked = await showSubmissionsDialog(c,
          title: 'T', maxMarks: 10, submissions: subs, canGrade: true);
    });
    await tester.tap(find.byTooltip('Submission actions').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Grade'));
    await tester.pumpAndSettle();
    expect(picked?['id'], 1);
  });

  testWidgets('marks outside 0 to max are refused; valid marks returned',
      (tester) async {
    Map<String, dynamic>? result;
    await _host(tester, (c) async {
      result = await showGradeSubmissionForm(c, maxMarks: 10);
    });
    await tester.enterText(find.widgetWithText(TextFormField, 'Marks *'), '11');
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Save grade'))
            .onPressed,
        isNull);
    expect(find.text('Enter 0 to 10.0'), findsOneWidget);
    expect(result, isNull);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Marks *'), '7.5');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save grade'));
    await tester.pumpAndSettle();
    expect(result, {'marks_awarded': 7.5});
  });

  testWidgets('existing grade and feedback are prefilled', (tester) async {
    await _host(tester, (c) async {
      await showGradeSubmissionForm(c,
          maxMarks: 10, current: {'marks_awarded': 8.0, 'feedback': 'ok'});
    });
    expect(find.widgetWithText(TextFormField, '8.0'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'ok'), findsOneWidget);
  });
}
