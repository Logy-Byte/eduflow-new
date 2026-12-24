import 'package:eduflow_app/widgets/eduflow_date_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 1280.0]) {
    testWidgets('all permitted years scroll in a three-column grid at $width',
        (t) async {
      t.view.physicalSize = Size(width, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      DateTime? result;
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Builder(
                  builder: (ctx) => TextButton(
                      onPressed: () async => result =
                          await showEduFlowDatePicker(
                              context: ctx,
                              initialDate: DateTime(2026, 5, 12),
                              firstDate: DateTime(1900, 7, 1),
                              lastDate: DateTime(2100, 6, 30)),
                      child: const Text('Open'))))));
      await t.tap(find.text('Open'));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('eduflow-year-select')));
      await t.pumpAndSettle();
      final grid = find.byKey(const ValueKey('eduflow-year-grid'));
      expect(grid, findsOneWidget);
      final yearA = find.byKey(const ValueKey('eduflow-year-2026'));
      final yearB = find.byKey(const ValueKey('eduflow-year-2027'));
      expect(yearA, findsOneWidget);
      expect(yearB, findsOneWidget);
      expect(t.getTopLeft(yearA).dy, t.getTopLeft(yearB).dy);
      expect(t.getTopLeft(yearA).dx, lessThan(t.getTopLeft(yearB).dx));
      final scrollable =
          find.descendant(of: grid, matching: find.byType(Scrollable));
      final previous = find.byKey(const ValueKey('eduflow-year-1990'));
      await t.scrollUntilVisible(previous, -200,
          scrollable: scrollable, maxScrolls: 30);
      await t.pumpAndSettle();
      await t.tap(previous);
      await t.pumpAndSettle();
      expect(find.text('May 1990'), findsOneWidget);
      await t.tap(find.text('Choose date'));
      await t.pumpAndSettle();
      expect(result, DateTime(1990, 5, 12));
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('short range never offers invalid years, clamps month at limits',
      (t) async {
    DateTime? result;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (ctx) => TextButton(
                    onPressed: () async => result = await showEduFlowDatePicker(
                        context: ctx,
                        initialDate: DateTime(2026, 9, 23),
                        firstDate: DateTime(2025, 5, 10),
                        lastDate: DateTime(2027, 2, 8)),
                    child: const Text('Open'))))));
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('eduflow-year-select')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('eduflow-year-2024')), findsNothing);
    expect(find.byKey(const ValueKey('eduflow-year-2028')), findsNothing);
    await t.tap(find.byKey(const ValueKey('eduflow-year-2027')));
    await t.pumpAndSettle();
    await t.tap(find.text('Choose date'));
    await t.pumpAndSettle();
    expect(result, DateTime(2027, 2, 8));
  });
}
