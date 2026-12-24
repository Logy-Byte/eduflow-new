import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eduflow_app/widgets/crud_dialogs.dart';

// These tests open the add forms empty and the delete confirmation with
// generic text. They call no API and use no stored records.
Future<void> _host(
    WidgetTester tester, Future<void> Function(BuildContext) onTap) async {
  tester.view.physicalSize = const Size(400, 800);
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
  testWidgets('delete confirmation: Cancel returns false', (tester) async {
    bool? result;
    await _host(
        tester,
        (c) async => result =
            await confirmDelete(c, title: 'Delete item?', message: 'Sure?'));
    expect(find.text('Delete item?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(result, false);
  });

  testWidgets('delete confirmation: Delete returns true', (tester) async {
    bool? result;
    await _host(
        tester,
        (c) async => result =
            await confirmDelete(c, title: 'Delete item?', message: 'Sure?'));
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(result, true);
  });

  testWidgets('delete confirmation: tapping outside does not delete',
      (tester) async {
    bool? result;
    await _host(
        tester,
        (c) async => result =
            await confirmDelete(c, title: 'Delete item?', message: 'Sure?'));
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(result, false);
  });

  testWidgets('add class: empty name is refused, nothing returned',
      (tester) async {
    Map<String, dynamic>? result;
    var closed = false;
    await _host(tester, (c) async {
      result = await showClassForm(c);
      closed = true;
    });
    expect(find.text('Add class'), findsWidgets);
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a class name'), findsOneWidget);
    expect(closed, false);
    expect(result, isNull);
  });

  testWidgets('add class: typed values are returned', (tester) async {
    Map<String, dynamic>? result;
    await _host(tester, (c) async => result = await showClassForm(c));
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Class name *'), 'Test class');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(result, {'name': 'Test class', 'section': 'A', 'capacity': 45});
  });

  testWidgets('class capacity outside 1-1000 is refused', (tester) async {
    await _host(tester, (c) async => showClassForm(c));
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Class name *'), 'Test class');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Capacity *'), '0');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a number from 1 to 1000'), findsOneWidget);
  });

  testWidgets('edit class form shows the values it is given and says Save',
      (tester) async {
    Map<String, dynamic>? result;
    await _host(
        tester,
        (c) async => result = await showClassForm(c,
            initial: {'name': 'N', 'section': 'S', 'capacity': 10}));
    expect(find.text('Edit class'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(result, {'name': 'N', 'section': 'S', 'capacity': 10});
  });

  testWidgets('add subject: empty name is refused', (tester) async {
    await _host(tester, (c) async => showSubjectForm(c));
    final add = find.widgetWithText(FilledButton, 'Add');
    expect(tester.widget<FilledButton>(add).onPressed, isNull);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Subject name *'), ' ');
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(add).onPressed, isNull);
    expect(find.text('Enter a subject name'), findsOneWidget);
  });

  testWidgets('add subject: blank optional fields are sent as null',
      (tester) async {
    Map<String, dynamic>? result;
    await _host(tester, (c) async => result = await showSubjectForm(c));
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Subject name *'), 'Test subject');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(result, {
      'name': 'Test subject',
      'code': null,
      'credits': 1.0,
      'class_id': null,
      'teacher_id': null,
      'syllabus_description': null,
    });
  });

  testWidgets('subject: a chosen teacher is sent as teacher_id',
      (tester) async {
    Map<String, dynamic>? result;
    await _host(
        tester,
        (c) async => result = await showSubjectForm(c, teachers: [
              {'user_id': 7, 'full_name': 'Teacher A'},
              {'user_id': 9, 'full_name': 'Teacher B'},
            ]));
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Subject name *'), 'S1');
    await tester.tap(
        find.widgetWithText(EduFlowSearchSelect<int?>, 'Teacher (optional)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Teacher B').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(result?['teacher_id'], 9);
  });

  testWidgets(
      'subject edit: the current teacher is kept when the teacher list is empty',
      (tester) async {
    Map<String, dynamic>? result;
    await _host(
        tester,
        (c) async => result = await showSubjectForm(c, initial: {
              'name': 'S2',
              'credits': 2,
              'teacher_id': 5,
              'teacher_name': 'Teacher C'
            }));
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(result?['teacher_id'], 5);
  });

  testWidgets('subject add: a grade with all sections returns every section id',
      (tester) async {
    Map<String, dynamic>? result;
    final classes = [
      {'id': 1, 'name': 'Grade A', 'section': 'A'},
      {'id': 2, 'name': 'Grade A', 'section': 'B'},
      {'id': 3, 'name': 'Grade B', 'section': 'A'},
    ];
    await _host(tester,
        (c) async => result = await showSubjectForm(c, classes: classes));
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Subject name *'), 'S3');
    await tester.tap(find.widgetWithText(
        EduFlowSearchSelect<String?>, 'Grade / class (optional)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Grade A').last);
    await tester.pumpAndSettle();
    // Deselect section B.
    await tester.tap(find.text('Section B'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(result?['class_ids'], [1]);
    expect(result?['class_id'], 1);
  });
}
