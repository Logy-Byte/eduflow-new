import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/core/hierarchy_adapter.dart';
import 'package:eduflow_app/core/tier_theme.dart';
import 'package:eduflow_app/widgets/dashboard_visualizations.dart';

void main() {
  final classes = List.generate(
      8,
      (i) => {
            'id': i + 1,
            'name': 'Class ${i + 1}',
            'section': 'A',
          });
  final students = [
    for (var i = 0; i < 8; i++)
      for (var j = 0; j <= i; j++) {'id': i * 10 + j, 'class_id': i + 1},
    {'id': 999, 'class_id': 999},
  ];
  final wings = HierarchyAdapter.buildWingSummaries(
      classes: classes,
      students: students,
      faculty: const [],
      institutionType: 'k12_school');

  test('chart parsing distinguishes zero, missing and invalid values', () {
    expect(dashboardPercent(0), 0);
    expect(dashboardPercent('92.5'), 92.5);
    expect(dashboardPercent(null), isNull);
    expect(dashboardPercent(-1), isNull);
    expect(dashboardPercent('NaN'), isNull);
    expect(dashboardPercent(101), isNull);
    final enrollment = dashboardClassEnrollment(wings, students);
    expect(enrollment.length, 8);
    expect(enrollment.map((c) => c.count).reduce((a, b) => a + b), 36);
  });

  for (final width in [320.0, 430.0]) {
    testWidgets('responsive charts at $width, dark and light', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      for (final dark in [false, true]) {
        await tester.pumpWidget(MaterialApp(
            theme: ThemeData(
                brightness: dark ? Brightness.dark : Brightness.light),
            home: Scaffold(
                body: SingleChildScrollView(
                    child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: DashboardVisualizations(
                          attendance: 92.5,
                          collection: 63,
                          showFees: true,
                          wings: wings,
                          students: students,
                          onWingSelected: (_) {},
                        ))))));
        await tester.pumpAndSettle();
        expect(find.text('92.5%'), findsOneWidget);
        expect(find.text('63%'), findsOneWidget);
        expect(find.text('Students by wing'), findsOneWidget);
        expect(find.text('Class enrollment'), findsOneWidget);
        await tester.ensureVisible(find.text('Points'));
        await tester.tap(find.text('Points'));
        await tester.pumpAndSettle();
        expect(find.text('Point height shows enrollment'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  }

  testWidgets('student and no-fee scopes never render school or fee graphs',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: DashboardVisualizations(
      attendance: null,
      collection: 99,
      showFees: false,
      studentScope: true,
    ))));
    expect(find.text('Attendance insight'), findsOneWidget);
    expect(find.text('Not available'), findsOneWidget);
    expect(find.text('Collected fees'), findsNothing);
    expect(find.text('Students by wing'), findsNothing);
  });
}
