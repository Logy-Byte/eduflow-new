import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/widgets/exam_form.dart';

Future<void> _open(WidgetTester tester, void Function(Map<String, dynamic>?) onResult, {Map<String, dynamic>? initial}) async {
  await tester.binding.setSurfaceSize(const Size(400, 800));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (ctx) => TextButton(
        onPressed: () async => onResult(await showExamForm(ctx, initial: initial)),
        child: const Text('open'),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('blocks empty name and bad dates', (tester) async {
    await _open(tester, (_) {});
    await tester.tap(find.text('Add'));
    await tester.pump();
    expect(find.text('Enter a name'), findsOneWidget);
    expect(find.text('Use YYYY-MM-DD'), findsNWidgets(2));
  });

  testWidgets('blocks an end date before the start date', (tester) async {
    await _open(tester, (_) {});
    final f = find.byType(TextFormField);
    await tester.enterText(f.at(0), 'x');
    await tester.enterText(f.at(1), '2030-06-01');
    await tester.enterText(f.at(2), '2030-01-01');
    await tester.tap(find.text('Add'));
    await tester.pump();
    expect(find.text('End must not be before start'), findsOneWidget);
  });

  testWidgets('returns typed values for a new exam', (tester) async {
    Map<String, dynamic>? out;
    await _open(tester, (r) => out = r);
    final f = find.byType(TextFormField);
    await tester.enterText(f.at(0), 'E1');
    await tester.enterText(f.at(1), '2030-01-01');
    await tester.enterText(f.at(2), '2030-01-05');
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(out, {'name': 'E1', 'exam_type': 'term', 'start_date': '2030-01-01', 'end_date': '2030-01-05'});
  });

  testWidgets('edit keeps the existing values and type', (tester) async {
    Map<String, dynamic>? out;
    await _open(tester, (r) => out = r,
        initial: {'name': 'E2', 'exam_type': 'final', 'start_date': '2030-02-01', 'end_date': '2030-02-03'});
    expect(find.text('Edit exam'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(out, {'name': 'E2', 'exam_type': 'final', 'start_date': '2030-02-01', 'end_date': '2030-02-03'});
  });

  testWidgets('cancel returns nothing', (tester) async {
    var called = false;
    Map<String, dynamic>? out = {'x': 1};
    await _open(tester, (r) {
      called = true;
      out = r;
    });
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(called, isTrue);
    expect(out, isNull);
  });
}
