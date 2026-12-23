import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/widgets/dashboard_visualizations.dart';
import 'package:eduflow_app/core/hierarchy_adapter.dart';

void main() {
  final slot = [
    {'day_of_week': 0, 'period_number': 1},
    {'day_of_week': 0, 'period_number': 1},
    {'day_of_week': 3, 'period_number': 2},
    {'day_of_week': -1, 'period_number': 1}
  ];
  final history = [
    {'date': '2026-12-02', 'status': 'present'},
    {'date': '2026-12-02', 'status': 'late'},
    {'date': '2026-12-06', 'status': 'absent'}
  ];
  final exams = [
    {'start_date': '2026-12-20', 'name': 'Science exam'}
  ];
  test('project actual dates and count only valid records', () {
    expect(dashboardWeekActivity(slot), {
      0: {1: 2},
      3: {2: 1}
    });
    final days = dashboardAttendanceCalendar(history);
    expect(days[DateTime(2026, 12, 2)], {'present', 'late'});
    expect(days[DateTime(2026, 12, 3)], isNull);
    expect(
        dashboardDatedEvents(exams: exams, notices: [
          {'title': 'notice without date'}
        ]).single.title,
        'Science exam');
  });
  final students = [
    {'id': 1, 'class_id': 1},
    {'id': 2, 'class_id': 1},
    {'id': 3, 'class_id': 2}
  ];
  final wings = HierarchyAdapter.buildWingSummaries(
      classes: [
        {'id': 1, 'name': 'Class 1'},
        {'id': 2, 'name': 'Class 9'}
      ],
      students: students,
      faculty: [],
      institutionType: 'k12_school');
  for (final width in [320.0, 390.0, 768.0, 1280.0]) {
    testWidgets('studio layout and roles at $width', (t) async {
      await t.binding.setSurfaceSize(Size(width, 1100));
      addTearDown(() => t.binding.setSurfaceSize(null));
      for (final dark in [false, true]) {
        for (final scoped in [false, true]) {
          await t.pumpWidget(MaterialApp(
              theme: ThemeData(
                  brightness: dark ? Brightness.dark : Brightness.light),
              home: Scaffold(
                  body: SingleChildScrollView(
                      child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: DashboardDataStudio(
                              kpis: const {
                                'today_attendance_percent': 92,
                                'fee_collection_percent': 75,
                                'total_students': 3
                              },
                              attendance: 80,
                              showFees: !scoped,
                              studentScope: scoped,
                              wings: wings,
                              students: students,
                              attendanceHistory: history,
                              timetable: slot,
                              exams: exams,
                              calendarMonth: DateTime(2026, 12)))))));
          await t.pumpAndSettle();
          expect(find.text('3 scheduled slots'), findsOneWidget);
          expect(find.text('Science exam'), findsNothing);
          final day = find.byTooltip('Dec 20: 1 loaded items');
          await t.ensureVisible(day);
          await t.tap(day);
          await t.pumpAndSettle();
          expect(find.text('Science exam'), findsOneWidget);
          await t.ensureVisible(find.text('Hide details'));
          await t.tap(find.text('Hide details'));
          await t.pumpAndSettle();
          expect(find.text('Science exam'), findsNothing);
          expect(find.text('Fee Collection'),
              scoped ? findsNothing : findsOneWidget);
          expect(find.text('Recorded attendance'),
              scoped ? findsOneWidget : findsNothing);
          expect(t.takeException(), isNull);
        }
      }
    });
  }
}
