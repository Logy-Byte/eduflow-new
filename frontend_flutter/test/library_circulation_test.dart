import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eduflow_app/widgets/library_circulation.dart';

// Plain maps shaped like the API lists. No server, nothing saved.
Future<void> _host(
    WidgetTester tester, Future<void> Function(BuildContext) go) async {
  tester.view.physicalSize = const Size(500, 900);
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
  final people = [
    {'user_id': 4, 'full_name': 'Person One'}
  ];

  testWidgets('issue needs a borrower', (tester) async {
    Map<String, dynamic>? result;
    var closed = false;
    await _host(tester, (c) async {
      result = await showIssueBookForm(c,
          bookTitle: 'B', people: people, today: DateTime(2030, 1, 1));
      closed = true;
    });
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Issue'))
            .onPressed,
        isNull);
    expect(closed, isFalse);
    expect(result, isNull);
  });

  testWidgets('issue returns the borrower and a due date 14 days out',
      (tester) async {
    Map<String, dynamic>? result;
    await _host(tester, (c) async {
      result = await showIssueBookForm(c,
          bookTitle: 'B', people: people, today: DateTime(2030, 1, 1));
    });
    await tester
        .tap(find.widgetWithText(EduFlowSearchSelect<int>, 'Borrower *'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Person One').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Issue'));
    await tester.pumpAndSettle();
    expect(result, {'user_id': 4, 'due_date': '2030-01-15'});
  });

  testWidgets('return list shows books out and returns the chosen id',
      (tester) async {
    Map<String, dynamic>? picked;
    await _host(tester, (c) async {
      picked = await showReturnBookDialog(c, issues: [
        {
          'id': 11,
          'book_title': 'T',
          'user_name': 'U',
          'due_date': '2030-01-15'
        },
        {
          'id': 12,
          'book_title': 'T2',
          'user_name': 'U2',
          'due_date': '2030-01-16'
        },
      ]);
    });
    expect(find.text('T2'), findsOneWidget);
    await tester.tap(find.text('T2'));
    await tester.pumpAndSettle();
    expect(find.text('Borrower'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Return'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm book return'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(picked, isNull);
    await tester.tap(find.widgetWithText(FilledButton, 'Return'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Confirm return'));
    await tester.pumpAndSettle();
    expect(picked?['id'], 12);
  });

  testWidgets('return list says so when nothing is out', (tester) async {
    await _host(tester, (c) async {
      await showReturnBookDialog(c, issues: []);
    });
    expect(find.text('No books are out right now.'), findsOneWidget);
  });

  test(
      'a date before today is overdue; today and later are not; unreadable counts as overdue',
      () {
    final today = DateTime(2030, 1, 10, 15, 30);
    expect(isOverdue('2030-01-09', today), isTrue);
    expect(isOverdue('2030-01-10', today), isFalse);
    expect(isOverdue('2030-02-01', today), isFalse);
    expect(isOverdue(null, today), isTrue);
    expect(isOverdue('soon', today), isTrue);
  });

  testWidgets('fine must be entered; 0 is accepted; negative is not',
      (tester) async {
    double? fine;
    var closed = false;
    await _host(tester, (c) async {
      fine = await showFineDialog(c, title: 'Return');
      closed = true;
    });
    await tester.tap(find.widgetWithText(FilledButton, 'Return book'));
    await tester.pumpAndSettle();
    expect(find.text('Enter 0 or more'), findsOneWidget);
    expect(closed, isFalse);
    await tester.enterText(find.byType(TextFormField), '-1');
    await tester.tap(find.widgetWithText(FilledButton, 'Return book'));
    await tester.pumpAndSettle();
    expect(closed, isFalse);
    await tester.enterText(find.byType(TextFormField), '0');
    await tester.tap(find.widgetWithText(FilledButton, 'Return book'));
    await tester.pumpAndSettle();
    expect(fine, 0.0);
  });
}
