import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/screens/inventory_screen.dart';
import 'package:eduflow_app/screens/campus_gate_screen.dart';
import 'package:eduflow_app/widgets/book_form.dart';
import 'package:eduflow_app/widgets/library_circulation.dart';
import 'package:eduflow_app/widgets/transport_live_board.dart';
import 'package:eduflow_app/widgets/transport_forms.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';

Future<void> _open(
    WidgetTester t, Future<void> Function(BuildContext) run) async {
  t.view.physicalSize = const Size(390, 844);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
      home: Scaffold(
          body: Builder(
              builder: (ctx) => TextButton(
                  onPressed: () => run(ctx), child: const Text('Open'))))));
  await t.tap(find.text('Open'));
  await t.pumpAndSettle();
}

void main() {
  test('stock filters, status mapping and count unit grammar', () {
    expect(inventoryIsLowStock({'available': 5, 'reorder_level': 2}), isFalse);
    expect(inventoryIsLowStock({'available': 1, 'reorder_level': 2}), isTrue);
    expect(inventoryStockStatus({'status': 'in_store'}), 'In store');
    expect(inventoryStockStatus({}), 'Not recorded');
    expect(inventoryQuantityText(1, 'boxes'), '1 box');
    expect(inventoryQuantityText(5, 'box'), '5 boxes');
  });
  test('completed inventory and library issues cannot be returned again', () {
    for (final isActive in [inventoryIssueIsActive, isActiveLibraryLoan]) {
      expect(isActive({'status': 'issued'}), isTrue);
      expect(isActive({'status': 'returned'}), isFalse);
      expect(
          isActive({'status': 'issued', 'return_date': '2030-03-01'}), isFalse);
      expect(
          isActive({'status': 'issued', 'returned_at': '2030-03-01'}), isFalse);
      expect(isActive({'status': 'cancelled'}), isFalse);
    }
  });
  test('visitor state aliases and unknown state never show signed out', () {
    expect(campusVisitorInside({'status': 'in'}), isTrue);
    expect(campusVisitorInside({'status': 'checked_in'}), isTrue);
    expect(campusVisitorInside({'status': 'checked_out'}), isFalse);
    expect(campusVisitorInside({'status': 'in', 'check_out_at': '2030-03-01'}),
        isFalse);
    expect(campusVisitorStatus({}), 'Status not recorded');
    expect(campusVisitorStatus({'status': 'checked_out'}), 'Signed out');
  });
  test('trip summary matches visible riders, missing status counts unmarked',
      () {
    expect(
        transportTripCounts([
          {'status': 'boarded'},
          {'status': 'dropped'},
          {'status': 'absent'},
          {},
          {'status': 'unmarked'},
        ]),
        {'boarded': 1, 'dropped': 1, 'absent': 1, 'unmarked': 2});
  });
  testWidgets('books-out excludes completed records and shows active loan only',
      (t) async {
    await _open(t, (c) async {
      await showReturnBookDialog(c, issues: [
        {
          'id': 1,
          'book_title': 'Completed book',
          'status': 'returned',
          'return_date': '2030-01-01'
        },
        {
          'id': 2,
          'book_title': 'Active book',
          'status': 'issued',
          'user_name': 'Test'
        },
      ]);
    });
    expect(find.text('Completed book'), findsNothing);
    expect(find.text('Active book'), findsOneWidget);
  });
  testWidgets('book copy reduction cannot undercut copies currently out',
      (t) async {
    await _open(t, (c) async {
      await showBookForm(c, initial: {
        'title': 'Book',
        'author': 'Writer',
        'total_copies': 12,
        'available_copies': 8
      });
    });
    await t.enterText(
        find.widgetWithText(TextFormField, 'Total copies *'), '1');
    await t.pumpAndSettle();
    expect(find.text('At least 4 copies currently on loan'), findsOneWidget);
    final save = find.widgetWithText(FilledButton, 'Save');
    expect(t.widget<FilledButton>(save).onPressed, isNull);
    await t.enterText(
        find.widgetWithText(TextFormField, 'Total copies *'), '4');
    await t.pumpAndSettle();
    expect(t.widget<FilledButton>(save).onPressed, isNotNull);
  });
  testWidgets('book validation stays local to the edited field', (t) async {
    await _open(t, (c) async {
      await showBookForm(c);
    });
    expect(find.text('Enter a title'), findsNothing);
    expect(find.text('Enter an author'), findsNothing);
    final copies = find.widgetWithText(TextFormField, 'Total copies *');
    await t.enterText(copies, '-1');
    await t.pumpAndSettle();
    expect(find.text('Enter a whole number from 0 to 100000'), findsOneWidget);
    expect(find.text('Enter a title'), findsNothing);
    expect(find.text('Enter an author'), findsNothing);
    expect(
        t
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Add'))
            .onPressed,
        isNull);
  });
  testWidgets('invalid bus capacity disables save and dirty cancel prompts',
      (t) async {
    await _open(t, (c) async {
      await showVehicleForm(c,
          routes: [], initial: {'registration': 'QA-BUS', 'capacity': 35});
    });
    await t.enterText(find.widgetWithText(TextFormField, 'Seats *'), '0');
    await t.pumpAndSettle();
    expect(
        t
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
            .onPressed,
        isNull);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(find.text('Unsaved changes'), findsOneWidget);
    await t.tap(find.text('Keep editing'));
    await t.pumpAndSettle();
    expect(find.text('Edit bus'), findsOneWidget);
  });
  testWidgets(
      'editing transport rider does not let a different student replace identity',
      (t) async {
    final students = <Map<String, dynamic>>[
      {'id': 1, 'full_name': 'Original Student'},
      {'id': 2, 'full_name': 'Other Student'}
    ];
    await _open(t, (c) async {
      await showRiderForm(c,
          students: students,
          routes: [
            {'id': 5, 'name': 'Route A'}
          ],
          loadStops: (_) async => [],
          initial: {'student_id': 1, 'route_id': 5});
    });
    final selector = find.byType(EduFlowSearchSelect<Map<String, dynamic>>);
    expect(
        t.widget<EduFlowSearchSelect<Map<String, dynamic>>>(selector).onChanged,
        isNull);
    expect(find.text('Original Student'), findsOneWidget);
  });
}
