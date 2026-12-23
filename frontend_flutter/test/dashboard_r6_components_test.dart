import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/widgets/dashboard_visualizations.dart';
import 'package:eduflow_app/core/hierarchy_adapter.dart';

void main() {
  testWidgets(
      'R6 real chart counts, merged enrollment, September date and navigation',
      (t) async {
    t.view.physicalSize = const Size(320, 880);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final students = [
      {'id': 1, 'class_id': 1},
      {'id': 2, 'class_id': 1},
      {'id': 3, 'class_id': 2},
    ];
    final wings = HierarchyAdapter.buildWingSummaries(
        classes: [
          {'id': 1, 'name': 'Class 1'},
          {'id': 2, 'name': 'Class 9'}
        ],
        students: students,
        faculty: [],
        institutionType: 'k12_school');
    DateTime? month;
    int? nav;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: DashboardDataStudio(
      attendance: 94,
      wings: wings,
      students: students,
      showFees: true,
      kpis: const {
        'fee_collection_percent': 82,
        'total_billed': 45000,
        'total_collected': 36900,
        'currency': 'INR'
      },
      timetable: const [
        {'day_of_week': 0, 'period_number': 1},
        {'day_of_week': 0, 'period_number': 3}
      ],
      calendarMonth: DateTime(2026, 9),
      onCalendarMonthChanged: (v) => month = v,
      exams: const [
        {'start_date': '2026-09-04', 'name': 'Science exam'}
      ],
      onNavigate: (v) => nav = v,
    )))));
    await t.pumpAndSettle();
    expect(find.text('94%'), findsOneWidget);
    expect(find.text('82%'), findsOneWidget);
    expect(find.text('INR 45000'), findsOneWidget);
    expect(find.text('Enrollment bars'), findsOneWidget);
    expect(find.text('Class points'), findsOneWidget);
    expect(find.text('Bars'), findsNothing);
    expect(find.text('P2'), findsOneWidget);
    expect(find.text('September 2026'), findsOneWidget);
    expect(find.text('Science exam'), findsNothing);
    await t.ensureVisible(find.byTooltip('Sep 4: 1 loaded items'));
    await t.tap(find.byTooltip('Sep 4: 1 loaded items'));
    await t.pumpAndSettle();
    expect(find.text('Hide details'), findsOneWidget);
    await t.ensureVisible(find.text('Science exam'));
    await t.tap(find.text('Science exam'));
    expect(nav, 7);
    await t.ensureVisible(find.byTooltip('Next activity month'));
    await t.tap(find.byTooltip('Next activity month'));
    await t.pumpAndSettle();
    expect(month, DateTime(2026, 10));
    expect(find.text('October 2026'), findsOneWidget);
    expect(find.text('Science exam'), findsNothing);
    expect(find.text('Hide details'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
