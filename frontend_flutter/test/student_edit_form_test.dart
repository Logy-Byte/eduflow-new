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

Future<void> _open(WidgetTester tester, void Function(Map<String, dynamic>?) done) async {
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () async => done(await showStudentEditForm(context,
                student: _student, classes: _classes)),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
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
    await tester.enterText(find.widgetWithText(TextFormField, 'Old Name'), '  ');
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter the full name'), findsOneWidget);
    expect(closed, isFalse);
    expect(result, isNull);
  });

  testWidgets('edited values are returned trimmed, with the class kept', (tester) async {
    Map<String, dynamic>? result;
    await _open(tester, (r) => result = r);
    await tester.enterText(find.widgetWithText(TextFormField, 'Old Name'), ' New Name ');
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
}
