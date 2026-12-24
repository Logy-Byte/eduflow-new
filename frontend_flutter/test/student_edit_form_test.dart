import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eduflow_app/widgets/student_edit_form.dart';

// The form is given plain maps shaped like the API response. No server, no records saved.
final _classes = [
  {'id': 1, 'name': 'A', 'section': 'X'},
  {'id': 2, 'name': 'B', 'section': 'Y'},
];
final _student = {
  'full_name': 'Old Name',
  'class_id': 1,
  'roll_number': '5',
  'phone': '',
  'parent_name': null,
  'parent_phone': null,
};

Future<void> _open(
    WidgetTester tester, void Function(Map<String, dynamic>?) done,
    {Future<void> Function(Map<String, dynamic>)? onSubmit}) async {
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () async => done(await showStudentEditForm(context,
                student: _student, classes: _classes, onSubmit: onSubmit)),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  expect(find.byType(BottomSheet), findsOneWidget);
}

void main() {
  testWidgets('opens filled with the current values', (tester) async {
    await _open(tester, (_) {});
    expect(find.widgetWithText(TextFormField, 'Old Name'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, '5'), findsOneWidget);
  });

  testWidgets('an empty name is refused', (tester) async {
    Map<String, dynamic>? result;
    var closed = false;
    await _open(tester, (r) {
      result = r;
      closed = true;
    });
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Old Name'), '  ');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter the full name'), findsOneWidget);
    expect(closed, isFalse);
    expect(result, isNull);
  });

  testWidgets('edited values are returned trimmed, with the class kept',
      (tester) async {
    Map<String, dynamic>? result;
    await _open(tester, (r) => result = r);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Old Name'), ' New Name ');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(result, {
      'full_name': 'New Name',
      'class_id': 1,
      'roll_number': '5',
      'phone': '',
      'parent_name': '',
      'parent_phone': '',
    });
  });

  testWidgets('cancel returns nothing', (tester) async {
    var called = false;
    Map<String, dynamic>? result = {'x': 1};
    await _open(tester, (r) {
      called = true;
      result = r;
    });
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(called, isTrue);
    expect(result, isNull);
  });
  testWidgets('edit submits once and remains busy until callback returns',
      (tester) async {
    final pending = Completer<void>();
    var calls = 0;
    Map<String, dynamic>? result;
    await _open(tester, (r) => result = r, onSubmit: (_) async {
      calls++;
      await pending.future;
    });
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pump();
    expect(calls, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull);
    expect(result, isNull);
    pending.complete();
    await tester.pumpAndSettle();
    expect(result?['full_name'], 'Old Name');
    expect(calls, 1);
  });
  testWidgets('changed bottom-sheet edit keeps or discards draft on close',
      (tester) async {
    var closed = false;
    await _open(tester, (_) => closed = true);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Old Name'), 'Changed Name');
    await tester.pump();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Unsaved changes'), findsOneWidget);
    expect(closed, false);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, 'Changed Name'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard changes'));
    await tester.pumpAndSettle();
    expect(closed, true);
    expect(find.text('Edit student'), findsNothing);
  });
}
