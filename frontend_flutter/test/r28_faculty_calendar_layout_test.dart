import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/widgets/attendance_month_calendar.dart';

void main() {
  for (final width in [320.0, 1000.0]) {
    testWidgets('actual approved leave label and rounded active day at $width',
        (t) async {
      await t.binding.setSurfaceSize(Size(width, 760));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Center(
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: AttendanceMonthCalendar(
                          initialMonth: DateTime(2026, 1),
                          records: const [
                            {'date': '2026-01-02', 'status': 'present'}
                          ],
                          approvedLeaves: const [
                            {
                              'status': 'approved',
                              'start_date': '2026-01-05',
                              'end_date': '2026-01-05',
                              'leave_type': 'medical leave'
                            },
                            {
                              'status': 'pending',
                              'start_date': '2026-01-06',
                              'end_date': '2026-01-06',
                              'leave_type': 'personal leave'
                            },
                          ]))))));
      await t.pumpAndSettle();
      expect(find.text('Medical leave'),
          width > 700 ? findsOneWidget : findsNothing);
      expect(find.text('Personal leave'), findsNothing);
      final leave = find.byKey(const ValueKey('attendance-day-2026-1-5'));
      final pending = find.byKey(const ValueKey('attendance-day-2026-1-6'));
      await t.tap(leave);
      await t.pumpAndSettle();
      final selected =
          t.widget<AnimatedContainer>(leave).decoration as BoxDecoration;
      expect(
          selected.borderRadius, const BorderRadius.all(Radius.circular(12)));
      expect(selected.border, isNotNull);
      expect(find.textContaining('Leave · Medical leave'), findsOneWidget);
      await t.tap(pending);
      await t.pumpAndSettle();
      expect(find.textContaining('No record'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
