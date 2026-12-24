import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eduflow_app/widgets/assignment_form.dart';

// No API and no records: the form is opened with empty class and subject lists.
Future<void> _open(
    WidgetTester tester, Future<void> Function(BuildContext) onTap,
    {double width = 400}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
            child: ElevatedButton(
                onPressed: () => onTap(context), child: const Text('open'))),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
      'without classes and subjects the form refuses to guess and returns nothing',
      (tester) async {
    Map<String, dynamic>? result = {'sentinel': true};
    await _open(
        tester,
        (c) async => result =
            await showAssignmentForm(c, classes: const [], subjects: const []));
    expect(find.text('Add a class and a subject first'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(result, isNull);
  });

  for (final width in [400.0, 1280.0]) {
    testWidgets('assignment validates only interacted field at $width',
        (tester) async {
      await _open(tester, (context) async {
        await showAssignmentForm(context, classes: [
          {'id': 101, 'name': 'Grade One', 'section': 'A'},
          {'id': 202, 'name': 'Grade Two', 'section': 'B'},
        ], subjects: [
          {'id': 11, 'class_id': 101, 'name': 'Maths'},
          {'id': 22, 'class_id': 202, 'name': 'Science'},
        ]);
      }, width: width);
      final titleError = find.text('Enter a title');
      final subjectError = find.text('Choose a subject');
      final marksError = find.text('Enter marks above 0 and up to 10000');
      for (final error in [titleError, subjectError, marksError]) {
        expect(error, findsNothing);
      }
      await tester
          .tap(find.widgetWithText(EduFlowSearchSelect<int>, 'Class *'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Grade Two - B'));
      await tester.pumpAndSettle();
      expect(find.text('Grade Two - B'), findsOneWidget);
      for (final error in [titleError, subjectError, marksError]) {
        expect(error, findsNothing,
            reason: 'Unrelated fields remain pristine after picking class');
      }
      final marks = find.byType(TextFormField).last;
      await tester.ensureVisible(marks);
      await tester.enterText(marks, '-2');
      await tester.pumpAndSettle();
      expect(marksError, findsOneWidget);
      expect(titleError, findsNothing);
      expect(subjectError, findsNothing);
      await tester.enterText(marks, '20');
      await tester.pumpAndSettle();
      expect(marksError, findsNothing);
      expect(
          tester
              .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Publish'))
              .onPressed,
          isNull);
      final state = tester.state<FormState>(find.byType(Form));
      expect(state.validate(), isFalse);
      await tester.pumpAndSettle();
      expect(titleError, findsOneWidget);
      expect(subjectError, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      'editing class with search drops old subject and preserves API identifiers',
      (tester) async {
    Map<String, dynamic>? result;
    await _open(tester, (c) async {
      result = await showAssignmentForm(c, classes: [
        {'id': 101, 'name': 'Grade One', 'section': 'A'},
        {'id': 202, 'name': 'Grade Two', 'section': 'B'},
      ], subjects: [
        {'id': 11, 'class_id': 101, 'name': 'Maths'},
        {'id': 22, 'class_id': 202, 'name': 'Science'},
      ], initial: {
        'title': 'Worksheet',
        'description': 'Finish the exercise',
        'max_marks': 50,
        'class_id': 101,
        'subject_id': 11,
        'due_date': '2030-06-01',
      });
    });
    expect(find.text('Maths'), findsOneWidget);
    final search = find.byKey(const ValueKey('eduflow-select-search'));
    await tester.tap(find.widgetWithText(EduFlowSearchSelect<int>, 'Class *'));
    await tester.pumpAndSettle();
    await tester.enterText(search, 'grade two');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Grade Two - B'));
    await tester.pumpAndSettle();
    expect(find.text('Maths'), findsNothing);
    await tester
        .tap(find.widgetWithText(EduFlowSearchSelect<int>, 'Subject *'));
    await tester.pumpAndSettle();
    expect(find.text('Maths'), findsNothing);
    await tester.enterText(search, 'science');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Science'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(result?['class_id'], 202);
    expect(result?['subject_id'], 22);
    expect(result?['title'], 'Worksheet');
    expect(tester.takeException(), isNull);
  });
}
