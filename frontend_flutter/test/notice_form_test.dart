import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eduflow_app/widgets/notice_form.dart';

// No API and no records: the notice form is opened empty.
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
  testWidgets('empty title and message are refused and nothing is returned',
      (tester) async {
    Map<String, dynamic>? result;
    await _open(tester, (c) async => result = await showNoticeForm(c));
    final publishBtn = find.widgetWithText(FilledButton, 'Publish Circular');
    await tester.ensureVisible(publishBtn);
    expect(tester.widget<FilledButton>(publishBtn).onPressed, isNull);
    final field = find.widgetWithText(TextFormField, 'Circular Title *');
    await tester.enterText(field, 'A draft');
    await tester.enterText(field, '');
    await tester.pumpAndSettle();
    expect(find.text('Enter a title'), findsOneWidget);
    expect(tester.widget<FilledButton>(publishBtn).onPressed, isNull);
    expect(result, isNull);
  });

  testWidgets('typed values are returned with default priority and audience',
      (tester) async {
    Map<String, dynamic>? result;
    await _open(tester, (c) async => result = await showNoticeForm(c));
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Circular Title *'), 'Test title');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Circular Details / Message *'),
        'Test message');
    await tester.pumpAndSettle();
    final publishBtn = find.widgetWithText(FilledButton, 'Publish Circular');
    await tester.ensureVisible(publishBtn);
    await tester.tap(publishBtn);
    await tester.pumpAndSettle();
    expect(result, {
      'title': 'Test title',
      'content': 'Test message',
      'priority': 'normal',
      'target_audience': 'all'
    });
  });

  testWidgets(
      'edit mode shows the given values, says Save, and an unknown audience falls back to all',
      (tester) async {
    Map<String, dynamic>? result;
    await _open(tester, (c) async {
      result = await showNoticeForm(c, initial: {
        'title': 'T',
        'content': 'C',
        'priority': 'urgent',
        'target_audience': 'x'
      });
    });
    expect(find.text('Edit notice'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(result, {
      'title': 'T',
      'content': 'C',
      'priority': 'urgent',
      'target_audience': 'all'
    });
  });
}
