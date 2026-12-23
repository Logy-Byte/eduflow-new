import 'package:eduflow_app/widgets/dashboard_visualizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 390.0, 1363.0]) {
    for (final dark in [false, true]) {
      testWidgets('centered aligned heatmap at $width dark=$dark', (t) async {
        t.view.physicalSize = Size(width, 820);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final shifted = <DateTime>[];
        await t.pumpWidget(MaterialApp(
            theme: ThemeData(
                brightness: dark ? Brightness.dark : Brightness.light),
            home: Scaffold(
                body: SingleChildScrollView(
                    child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: DashboardDataStudio(
                            kpis: const {},
                            showFees: false,
                            studentScope: true,
                            attendanceHistory: const [],
                            timetable: const [],
                            exams: const [
                              {
                                'start_date': '2026-09-17',
                                'name': 'Science exam'
                              }
                            ],
                            calendarMonth: DateTime(2026, 9),
                            onCalendarMonthChanged: shifted.add))))));
        await t.pumpAndSettle();
        final sep17 = find.byTooltip('Sep 17: 1 loaded items');
        await t.ensureVisible(sep17);
        await t.pumpAndSettle();
        expect(find.text('Science exam'), findsNothing);
        final date = t.getRect(sep17);
        final sep10 = t.getRect(find.byTooltip('Sep 10: 0 loaded items'));
        final sep16 = t.getRect(find.byTooltip('Sep 16: 0 loaded items'));
        // Equal weekdays align across week columns; adjacent weekdays stack.
        expect(date.center.dy, closeTo(sep10.center.dy, .01));
        expect(date.center.dx, closeTo(sep16.center.dx, .01));
        expect(date.height, greaterThanOrEqualTo(44));
        if (width >= 390) expect(date.width, greaterThanOrEqualTo(44));
        expect(date.left, greaterThanOrEqualTo(0));
        expect(date.right, lessThanOrEqualTo(width));
        expect(t.getCenter(find.text('Less')).dx,
            lessThan(t.getCenter(find.text('More')).dx));
        final legendCenter = (t.getCenter(find.text('Less')).dx +
                t.getCenter(find.text('More')).dx) /
            2;
        // The heatmap and its centered legend share the same chart column.
        expect(legendCenter, closeTo(width / 2, 30));
        await t.tap(sep17);
        await t.pumpAndSettle();
        expect(find.text('Science exam'), findsOneWidget);
        await t.ensureVisible(find.byTooltip('Next activity month'));
        await t.tap(find.byTooltip('Next activity month'));
        await t.pumpAndSettle();
        expect(shifted.single, DateTime(2026, 10));
        expect(find.text('Science exam'), findsNothing);
        expect(t.takeException(), isNull);
      });
    }
  }
}
