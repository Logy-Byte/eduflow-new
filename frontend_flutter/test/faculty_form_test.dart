import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eduflow_app/widgets/faculty_form.dart';
import 'package:eduflow_app/widgets/faculty_edit_form.dart';
import 'package:eduflow_app/widgets/student_form_controls.dart';

// No API and no records: the form is opened empty.
Future<void> _open(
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
  expect(find.byType(BottomSheet), findsOneWidget);
}

Finder _field(String label) => find.descendant(
    of: find
        .byWidgetPredicate((w) => w is StudentFormField && w.label == label),
    matching: find.byType(TextFormField));

Future<void> _enter(WidgetTester t, String label, String value) async {
  await t.ensureVisible(_field(label));
  await t.enterText(_field(label), value);
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
      'empty name, email and password are refused with inline validation',
      (tester) async {
    Map<String, dynamic>? result;
    await _open(tester, (c) async => result = await showFacultyForm(c));
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Add'))
            .onPressed,
        isNull);
    await _enter(tester, 'Full name', ' ');
    await _enter(tester, 'Email', 'bad');
    await _enter(tester, 'First password', '');
    await _enter(tester, 'Confirm first password', '');
    expect(find.text('Enter the full name'), findsOneWidget);
    expect(find.text('Enter a valid email format'), findsOneWidget);
    expect(find.text('Use at least 8 characters'), findsOneWidget);
    expect(result, isNull);
  });

  testWidgets('7 character password and mismatched confirmation are refused',
      (tester) async {
    Map<String, dynamic>? result;
    await _open(tester, (c) async => result = await showFacultyForm(c));
    await _enter(tester, 'Full name', 'A B');
    await _enter(tester, 'Email', 'a@b.co');
    await _enter(tester, 'First password', '1234567');
    await _enter(tester, 'Confirm first password', '1234567');
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Add'))
            .onPressed,
        isNull);
    await _enter(tester, 'First password', '12345678');
    expect(find.text('Passwords must match'), findsOneWidget);
    expect(result, isNull);
  });

  testWidgets(
      'typed values returned, blank optionals and confirmation excluded',
      (tester) async {
    Map<String, dynamic>? result;
    await _open(tester, (c) async => result = await showFacultyForm(c));
    await _enter(tester, 'Full name', ' A B ');
    await _enter(tester, 'Email', ' a@b.co ');
    await _enter(tester, 'First password', '12345678');
    await _enter(tester, 'Confirm first password', '12345678');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(result,
        {'full_name': 'A B', 'email': 'a@b.co', 'password': '12345678'});
  });

  testWidgets('add async callback receives one request while controls disabled',
      (tester) async {
    final pending = Completer<void>();
    int calls = 0;
    Map<String, dynamic>? result;
    await _open(
        tester,
        (c) async =>
            result = await showFacultyForm(c, onSubmit: (values) async {
              calls++;
              expect(values.keys, isNot(contains('confirm')));
              await pending.future;
            }));
    await _enter(tester, 'Full name', 'A B');
    await _enter(tester, 'Email', 'a@b.co');
    await _enter(tester, 'First password', '12345678');
    await _enter(tester, 'Confirm first password', '12345678');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pump();
    expect(calls, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull);
    expect(result, isNull);
    pending.complete();
    await tester.pumpAndSettle();
    expect(result?['full_name'], 'A B');
  });

  testWidgets(
      'edit retains payload without email/password and refuses empty name',
      (tester) async {
    Map<String, dynamic>? result;
    await _open(
        tester,
        (c) async => result = await showFacultyEditForm(c, teacher: {
              'full_name': 'Jane Doe',
              'employee_code': '001',
              'specialization': 'Math'
            }));
    await _enter(tester, 'Full name', '');
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
            .onPressed,
        isNull);
    await _enter(tester, 'Full name', ' Jane New ');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(result, {
      'full_name': 'Jane New',
      'phone': '',
      'designation': '',
      'employee_code': '001',
      'qualification': '',
      'specialization': 'Math'
    });
  });
}
