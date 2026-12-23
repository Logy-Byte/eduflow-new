import 'package:eduflow_app/widgets/eduflow_spring_switch.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/widgets/setup_forms.dart';

Future<Map<String, dynamic>?> _open(WidgetTester tester, Widget form) async {
  Map<String, dynamic>? result;
  var done = false;
  await tester.binding.setSurfaceSize(const Size(400, 800));
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (ctx) => Scaffold(
        body: TextButton(
          onPressed: () async {
            result = await showDialog<Map<String, dynamic>>(
                context: ctx, builder: (_) => form);
            done = true;
          },
          child: const Text('open'),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  addTearDown(() => tester.binding.setSurfaceSize(null));
  return Future.value(done ? result : null);
}

Future<void> chooseDate(
    WidgetTester t, Finder field, int year, int month, int day) async {
  await t.tap(field);
  await t.pumpAndSettle();
  final yearField = find.widgetWithText(DropdownButtonFormField<int>, 'Year');
  await t.tap(yearField);
  await t.pumpAndSettle();
  final yearItem = find.text('$year').last;
  await t.ensureVisible(yearItem);
  await t.tap(yearItem);
  await t.pumpAndSettle();
  final monthField = find.widgetWithText(DropdownButtonFormField<int>, 'Month');
  await t.tap(monthField);
  await t.pumpAndSettle();
  const names = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December'
  ];
  await t.tap(find.text(names[month - 1]).last);
  await t.pumpAndSettle();
  await t.tap(find.text('$day').last);
  await t.pumpAndSettle();
  await t.tap(find.text('Choose date').last);
  await t.pumpAndSettle();
}

void main() {
  test('parseClock accepts only valid 24-hour times', () {
    expect(parseClock('08:30'), 510);
    expect(parseClock('8:05'), 485);
    expect(parseClock('24:00'), isNull);
    expect(parseClock('12:60'), isNull);
    expect(parseClock('abc'), isNull);
    expect(parseClock(''), isNull);
  });

  testWidgets('academic year form blocks empty and reversed dates',
      (tester) async {
    await _open(tester, const AcademicYearForm());
    await tester.tap(find.text('Add'));
    await tester.pump();
    expect(find.text('Enter a name'), findsOneWidget);
    expect(find.text('Use YYYY-MM-DD'), findsNWidgets(2));

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'x');
    await chooseDate(tester, fields.at(1), 2030, 6, 1);
    await chooseDate(tester, fields.at(2), 2030, 1, 1);
    await tester.tap(find.text('Add'));
    await tester.pump();
    expect(find.text('End must not be before start'), findsOneWidget);
  });

  testWidgets('academic year form returns the typed values', (tester) async {
    Map<String, dynamic>? out;
    await tester.binding.setSurfaceSize(const Size(400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (ctx) => TextButton(
          onPressed: () async => out = await showAcademicYearForm(ctx),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Y1');
    await chooseDate(tester, fields.at(1), 2030, 1, 1);
    await chooseDate(tester, fields.at(2), 2030, 12, 31);
    await tester.tap(find.byType(EduFlowSpringSwitchTile));
    await tester.pump();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(out, {
      'name': 'Y1',
      'start_date': '2030-01-01',
      'end_date': '2030-12-31',
      'is_current': true
    });
  });

  testWidgets('shift form blocks bad times and end before start',
      (tester) async {
    await _open(tester, const ShiftForm());
    await tester.tap(find.text('Add'));
    await tester.pump();
    expect(find.text('Enter a name'), findsOneWidget);
    expect(find.text('Use HH:MM, 24-hour'), findsNWidgets(2));
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'x');
    await tester.enterText(fields.at(2), '10:00');
    await tester.enterText(fields.at(3), '09:00');
    await tester.tap(find.text('Add'));
    await tester.pump();
    expect(find.text('End must be after start'), findsOneWidget);
  });

  testWidgets('shift form returns the typed values and keeps the type',
      (tester) async {
    Map<String, dynamic>? out;
    await tester.binding.setSurfaceSize(const Size(400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (ctx) => TextButton(
          onPressed: () async => out = await showShiftForm(ctx, initial: {
            'name': 'S1',
            'code': null,
            'shift_type': 'evening',
            'start_time': '09:00',
            'end_time': '10:30',
          }),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Edit shift'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(out, {
      'name': 'S1',
      'code': null,
      'shift_type': 'evening',
      'start_time': '09:00',
      'end_time': '10:30'
    });
  });
}
