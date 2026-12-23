import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/widgets/dashboard_visualizations.dart';
import 'package:eduflow_app/core/hierarchy_adapter.dart';

void main() {
  for (final width in [320.0, 1200.0]) {
    testWidgets('120 connected classes render lazy chart at $width', (t) async {
      t.view.physicalSize = Size(width, 840);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final classes = List.generate(
          120,
          (i) => {
                'id': i + 1,
                'name':
                    'Grade 2 · Section ${(i + 1).toString().padLeft(3, '0')}'
              });
      final students =
          List.generate(480, (i) => {'id': i + 1, 'class_id': i % 120 + 1});
      final wings = HierarchyAdapter.buildWingSummaries(
          classes: classes,
          students: students,
          faculty: [],
          institutionType: 'k12_school');
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: SingleChildScrollView(
                  child: DashboardDataStudio(
                      wings: wings,
                      students: students,
                      attendance: 93,
                      kpis: const {
            'total_students': 480,
            'total_classes': 120
          })))));
      await t.pumpAndSettle();
      final chart = find.byKey(const ValueKey('large-class-enrollment-chart'));
      await t.ensureVisible(chart);
      await t.pumpAndSettle();
      expect(chart, findsOneWidget);
      final visible =
          find.descendant(of: chart, matching: find.byType(Tooltip));
      expect(visible.evaluate().length, lessThan(40));
      final state = t.state<ScrollableState>(
          find.descendant(of: chart, matching: find.byType(Scrollable)));
      state.position.jumpTo(state.position.maxScrollExtent);
      await t.pumpAndSettle();
      expect(
          find.descendant(
              of: chart,
              matching: find.byTooltip('Grade 2 · Section 120: 4 students')),
          findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
