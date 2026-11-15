import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eduflow_app/widgets/board_form.dart';

void main() {
  testWidgets('empty board refused, typed board returned trimmed, prefilled', (tester) async {
    String? result = 'unset';
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => Scaffold(
          body: ElevatedButton(
            onPressed: () async => result = await showBoardForm(c, current: 'CBSE'),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextFormField, 'CBSE'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '   ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a board or affiliation'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '  ICSE ');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(result, 'ICSE');
  });
}
