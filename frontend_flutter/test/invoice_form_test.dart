import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eduflow_app/widgets/invoice_form.dart';

void main() {
  testWidgets('needs student, title, positive amount and due date',
      (tester) async {
    tester.view.physicalSize = const Size(700, 1100);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    Map<String, dynamic>? result;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => Scaffold(
          body: ElevatedButton(
            onPressed: () async => result = await showInvoiceForm(c, students: [
              {'id': 4, 'full_name': 'Ann'},
            ]),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create invoice'));
    await tester.pumpAndSettle();
    expect(find.text('Choose a student'), findsOneWidget);
    expect(find.text('Enter a title'), findsOneWidget);
    expect(find.text('Enter an amount greater than zero'), findsOneWidget);
    expect(find.text('Choose a due date'), findsOneWidget);
    expect(result, isNull);

    await tester.tap(find.byType(EduFlowSearchSelect<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ann').last);
    await tester.pumpAndSettle();
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Fee title *'), 'Term 1');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount (INR) *'), '0');
    await tester.tap(find.text('Create invoice'));
    await tester.pumpAndSettle();
    expect(find.text('Enter an amount greater than zero'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount (INR) *'), '1500');
    await tester.tap(find.widgetWithText(TextFormField, 'Due date *'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose date'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create invoice'));
    await tester.pumpAndSettle();
    expect(result?['student_id'], 4);
    expect(result?['title'], 'Term 1');
    expect(result?['total_amount'], 1500.0);
    expect(
        RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(result?['due_date']), isTrue);
  });
}
