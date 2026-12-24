import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eduflow_app/widgets/transport_forms.dart';

// No API and no records: every form is opened empty, like a first-time school.
Future<void> _open(
    WidgetTester tester, Future<void> Function(BuildContext) onTap) async {
  tester.view.physicalSize = const Size(400, 900);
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
  testWidgets('a route with no name is refused', (tester) async {
    Map<String, dynamic>? result;
    await _open(tester, (c) async => result = await showRouteForm(c));
    expect(
        tester
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Add route'))
            .onPressed,
        isNull);
    expect(result, isNull);
  });

  testWidgets('route values come back with the fee as a number',
      (tester) async {
    Map<String, dynamic>? result;
    await _open(tester, (c) async => result = await showRouteForm(c));
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Route name *'), 'Route 4 - KPHB');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Starts at (optional)'), 'KPHB');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Monthly fee (₹)'), '1500');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add route'));
    await tester.pumpAndSettle();
    expect(result, {
      'name': 'Route 4 - KPHB',
      'code': null,
      'start_point': 'KPHB',
      'end_point': null,
      'monthly_fee': 1500.0,
    });
  });

  testWidgets('a negative fee is refused', (tester) async {
    await _open(tester, (c) async => showRouteForm(c));
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Route name *'), 'Route 1');
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Monthly fee (₹)'), '-5');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add route'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a monthly fee of 0 or more'), findsOneWidget);
  });

  testWidgets('a new stop starts at the end of the route', (tester) async {
    Map<String, dynamic>? result;
    await _open(
        tester, (c) async => result = await showStopForm(c, nextSequence: 4));
    expect(find.text('4'), findsOneWidget);
    await tester.enterText(
        find.widgetWithText(TextFormField, 'Stop name *'), 'Nizampet X Roads');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add stop'));
    await tester.pumpAndSettle();
    expect(result, {
      'name': 'Nizampet X Roads',
      'sequence': 4,
      'pickup_time': null,
      'drop_time': null,
      'monthly_fee': null,
    });
  });

  testWidgets('a bus needs a registration and a sane seat count',
      (tester) async {
    Map<String, dynamic>? result;
    await _open(tester,
        (c) async => result = await showVehicleForm(c, routes: const []));
    await tester.enterText(find.widgetWithText(TextFormField, 'Seats *'), '0');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add bus'));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Add bus'))
            .onPressed,
        isNull);
    expect(find.text('Enter a seat count from 1 to 200'), findsOneWidget);
    expect(result, isNull);
  });

  testWidgets('a rider must name a student and a route', (tester) async {
    await _open(
        tester,
        (c) async => showRiderForm(
              c,
              students: const [],
              routes: const [],
              loadStops: (_) async => const [],
            ));
    expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Assign'))
            .onPressed,
        isNull);
  });
}
