import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eduflow_app/widgets/faculty_form.dart';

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
}

void main() {
  testWidgets('empty name, email and password are refused', (tester) async {
    Map<String, dynamic>? result;
    await _open(tester, (c) async => result = await showFacultyForm(c));
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text('Enter the full name'), findsOneWidget);
    expect(find.text('Enter a valid email'), findsOneWidget);
    expect(find.text('Use at least 8 characters'), findsOneWidget);
    expect(result, isNull);
  });

  testWidgets('a 7 character password is refused', (tester) async {
    Map<String, dynamic>? result;
    await _open(tester, (c) async => result = await showFacultyForm(c));
    await tester.enterText(find.widgetWithText(TextFormField, 'Full name'), 'A B');
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), 'a@b.co');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'First password'), '1234567');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text('Use at least 8 characters'), findsOneWidget);
    expect(result, isNull);
  });

  testWidgets('typed values are returned; blank optional fields are left out',
      (tester) async {
    Map<String, dynamic>? result;
    await _open(tester, (c) async => result = await showFacultyForm(c));
    await tester.enterText(find.widgetWithText(TextFormField, 'Full name'), ' A B ');
    await tester.enterText(find.widgetWithText(TextFormField, 'Email'), ' a@b.co ');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'First password'), '12345678');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(result, {
      'full_name': 'A B',
      'email': 'a@b.co',
      'password': '12345678',
    });
  });
}
