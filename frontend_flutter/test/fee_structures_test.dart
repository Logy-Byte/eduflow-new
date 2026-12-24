import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eduflow_app/widgets/fee_structures.dart';
import 'package:eduflow_app/widgets/submit_work_form.dart';

Future<void> _open(
    WidgetTester t, Future<void> Function(BuildContext) go) async {
  t.view.physicalSize = const Size(700, 1200);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    home: Builder(
      builder: (c) => Scaffold(
          body: ElevatedButton(
              onPressed: () => go(c), child: const Text('open'))),
    ),
  ));
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
}

void main() {
  final structs = [
    {
      'class_name': 'Class - A',
      'category_name': 'Tuition',
      'amount': 5000.0,
      'frequency': 'term'
    },
  ];

  testWidgets('list shows fees; manage buttons only with permission',
      (t) async {
    await _open(
        t,
        (c) async => await showFeeStructuresDialog(c,
            structures: structs, canManage: false));
    expect(find.textContaining('Class - A: Tuition'), findsOneWidget);
    expect(find.text('New category'), findsNothing);
    expect(find.text('Set class fee'), findsNothing);
  });

  testWidgets('manage buttons return their action', (t) async {
    FeeStructureAction? a;
    await _open(
        t,
        (c) async => a =
            await showFeeStructuresDialog(c, structures: [], canManage: true));
    expect(find.text('No fees are set for any class yet.'), findsOneWidget);
    await t.tap(find.text('Set class fee'));
    await t.pumpAndSettle();
    expect(a, FeeStructureAction.addStructure);
  });

  testWidgets('category needs a name', (t) async {
    Map<String, dynamic>? r;
    await _open(t, (c) async => r = await showFeeCategoryForm(c));
    final save = find.widgetWithText(FilledButton, 'Save');
    expect(t.widget<FilledButton>(save).onPressed, isNull);
    await t.enterText(
        find.widgetWithText(TextFormField, 'Category name *'), ' Lab ');
    await t.pumpAndSettle();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(r, {'name': 'Lab'});
  });

  testWidgets('class fee needs every field and a positive amount', (t) async {
    Map<String, dynamic>? r;
    await _open(
        t,
        (c) async => r = await showFeeStructureForm(c, classes: [
              {'id': 1, 'name': 'Class', 'section': 'A'}
            ], categories: [
              {'id': 2, 'name': 'Tuition'}
            ]));
    final save = find.widgetWithText(FilledButton, 'Save');
    expect(t.widget<FilledButton>(save).onPressed, isNull);
    await t.enterText(
        find.widgetWithText(TextFormField, 'Amount (INR) *'), '-5');
    await t.pumpAndSettle();
    expect(find.text('Enter an amount greater than zero'), findsOneWidget);
    expect(t.widget<FilledButton>(save).onPressed, isNull);
    await t.tap(find.widgetWithText(EduFlowSearchSelect<int>, 'Class *'));
    await t.pumpAndSettle();
    await t.tap(find.text('Class - A').last);
    await t.pumpAndSettle();
    await t
        .tap(find.widgetWithText(EduFlowSearchSelect<int>, 'Fee category *'));
    await t.pumpAndSettle();
    await t.tap(find.text('Tuition').last);
    await t.pumpAndSettle();
    await t.enterText(
        find.widgetWithText(TextFormField, 'Amount (INR) *'), '5000');
    await t
        .tap(find.widgetWithText(DropdownButtonFormField<String>, 'Charged *'));
    await t.pumpAndSettle();
    await t.tap(find.text('Every term').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(r, {
      'class_id': 1,
      'fee_category_id': 2,
      'amount': 5000.0,
      'frequency': 'term'
    });
  });

  testWidgets('student answer cannot be empty', (t) async {
    Map<String, dynamic>? r;
    await _open(t, (c) async => r = await showSubmitWorkForm(c, title: 'HW'));
    await t.tap(find.text('Submit'));
    await t.pumpAndSettle();
    expect(find.text('Write your answer first'), findsOneWidget);
    await t.enterText(find.byType(TextFormField), ' done ');
    await t.tap(find.text('Submit'));
    await t.pumpAndSettle();
    expect(r, {'content': 'done'});
  });

  testWidgets('class fee form hints at creating a category when none exist',
      (t) async {
    await _open(
        t,
        (c) async => await showFeeStructureForm(c, classes: [
              {'id': 1, 'name': 'Class', 'section': 'A'}
            ], categories: []));
    expect(
        find.text('No categories yet. Close this and tap New category first.'),
        findsOneWidget);
  });

  testWidgets('class fee form shows no hint when categories exist', (t) async {
    await _open(
        t,
        (c) async => await showFeeStructureForm(c, classes: [
              {'id': 1, 'name': 'Class', 'section': 'A'}
            ], categories: [
              {'id': 2, 'name': 'Tuition'}
            ]));
    expect(find.textContaining('No categories yet'), findsNothing);
  });
}
