import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eduflow_app/widgets/timetable_slot_form.dart';

// Plain maps shaped like the API lists. No server, nothing saved.
final _subjects = [
  {'id': 7, 'name': 'Maths'}
];
final _teachers = [
  {'user_id': 9, 'full_name': 'T One'}
];

Future<void> _open(
    WidgetTester tester, void Function(Map<String, dynamic>?) done) async {
  tester.view.physicalSize = const Size(400, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: ElevatedButton(
            onPressed: () async => done(await showTimetableSlotForm(context,
                subjects: _subjects, teachers: _teachers)),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _fill(WidgetTester tester,
    {String period = '2', String start = '09:00', String end = '09:45'}) async {
  await tester.enterText(
      find.widgetWithText(TextFormField, 'Period number (1 to 8) *'), period);
  await tester.enterText(
      find.widgetWithText(TextFormField, 'Start time *'), start);
  await tester.enterText(find.widgetWithText(TextFormField, 'End time *'), end);
}

void main() {
  testWidgets('empty form is refused', (tester) async {
    Map<String, dynamic>? result;
    var closed = false;
    await _open(tester, (r) {
      result = r;
      closed = true;
    });
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    // The form arrives with a period and times already filled in, so the only
    // thing missing on open is the subject.
    expect(find.text('Choose a subject'), findsOneWidget);
    expect(closed, isFalse);
    expect(result, isNull);

    // Clearing the period is refused too.
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Period number (1 to 8) *'), '');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a number from 1 to 8'), findsOneWidget);
    expect(closed, isFalse);
    expect(result, isNull);
  });

  testWidgets('bad period, time format and end before start are refused',
      (tester) async {
    await _open(tester, (_) {});
    await _fill(tester, period: '9', start: '9am', end: '09:00');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a number from 1 to 8'), findsOneWidget);
    expect(find.text('Use 24 hour time like 09:00'), findsOneWidget);

    await _fill(tester, start: '10:00', end: '09:00');
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text('End must be after the start'), findsOneWidget);
  });

  testWidgets('valid values are returned; faculty is optional', (tester) async {
    Map<String, dynamic>? result;
    await _open(tester, (r) => result = r);
    await tester
        .tap(find.widgetWithText(EduFlowSearchSelect<int>, 'Subject *'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Maths').last);
    await tester.pumpAndSettle();
    await _fill(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(result, {
      'slot_type': 'regular',
      'subject_id': 7,
      'period_number': 2,
      'start_time': '09:00',
      'end_time': '09:45',
    });
  });
}
