import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eduflow_app/widgets/book_form.dart';

// No API and no records: the book form is opened empty.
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
  testWidgets('empty title, author and copies are refused', (tester) async {
    Map<String, dynamic>? result;
    await _open(tester, (c) async => result = await showBookForm(c));
    final submit = find.widgetWithText(FilledButton, 'Add');
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Total copies *'), '-1');
    await tester.pumpAndSettle();
    expect(find.text('Enter a whole number from 0 to 100000'), findsOneWidget);
    expect(tester.widget<FilledButton>(submit).onPressed, isNull);
    expect(result, isNull);
  });

  testWidgets('typed values are returned; blank optional fields become null',
      (tester) async {
    Map<String, dynamic>? result;
    await _open(tester, (c) async => result = await showBookForm(c));
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Title *'), 'Test title');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Author *'), 'Test author');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Total copies *'), '3');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(result, {
      'title': 'Test title',
      'author': 'Test author',
      'isbn': null,
      'total_copies': 3,
      'rack_number': null
    });
  });

  testWidgets('copies must be a whole number', (tester) async {
    await _open(tester, (c) async => showBookForm(c));
    await tester.enterText(find.widgetWithText(TextFormField, 'Title *'), 'T');
    await tester.enterText(find.widgetWithText(TextFormField, 'Author *'), 'A');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Total copies *'), '2.5');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a whole number from 0 to 100000'), findsOneWidget);
  });
}
