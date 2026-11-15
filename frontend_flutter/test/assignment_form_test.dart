import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eduflow_app/widgets/assignment_form.dart';

// No API and no records: the form is opened with empty class and subject lists.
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
}
