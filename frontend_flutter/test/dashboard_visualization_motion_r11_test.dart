import 'package:eduflow_app/core/hierarchy_adapter.dart';
import 'package:eduflow_app/widgets/dashboard_visualizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
      faculty: const [],
      institutionType: 'k12_school');
  for (final reduced in [false, true]) {
    testWidgets('R11 chart motion finite and exact under reduced=$reduced',
        (t) async {
      t.view.physicalSize = const Size(320, 820);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
          theme: ThemeData.dark(),
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
              child: child!),
          home: Scaffold(
              body: SingleChildScrollView(
                  child: DashboardDataStudio(
            attendance: 75,
            showFees: true,
            students: students,
            wings: wings,
            kpis: const {
              'fee_collection_percent': 63,
              'total_billed': 100,
              'total_collected': 63,
              'currency': 'INR'
            },
          )))));
      final gauge = find.byKey(const ValueKey('attendance-speedometer'));
      final fee = find.byKey(const ValueKey('fee-liquid-progress'));
      final pie = find.byKey(const ValueKey('student-distribution-pie'));
      expect(find.text('75%'), findsOneWidget);
      expect(find.text('63%'), findsOneWidget);
      final dynamic initialNeedle = t.widget<CustomPaint>(gauge).painter;
      if (reduced) {
        expect(initialNeedle.value, 75);
      } else {
        expect(initialNeedle.value, lessThan(75));
      }
      await t.pumpAndSettle();
      final dynamic needle = t.widget<CustomPaint>(gauge).painter;
      expect(needle.value, 75);
      await t.ensureVisible(fee);
      await t.pumpAndSettle();
      final dynamic feePainter = t.widget<CustomPaint>(fee).painter;
      expect(feePainter.rate, 63);
      expect(feePainter.progress, 1);
      await t.ensureVisible(pie);
      await t.pumpAndSettle();
      final dynamic distribution = t.widget<CustomPaint>(pie).painter;
      expect(distribution.counts.fold<int>(0, (int a, int b) => a + b), 3);
      expect(distribution.progress, 1);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets('R11 null attendance and fee do not draw a fake zero rate',
      (t) async {
    await t.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: SingleChildScrollView(
                child: DashboardDataStudio(showFees: true)))));
    await t.pumpAndSettle();
    final dynamic gauge = t
        .widget<CustomPaint>(
            find.byKey(const ValueKey('attendance-speedometer')))
        .painter;
    final dynamic fee = t
        .widget<CustomPaint>(find.byKey(const ValueKey('fee-liquid-progress')))
        .painter;
    expect(gauge.value, isNull);
    expect(fee.rate, isNull);
    expect(find.text('Not available'), findsOneWidget);
    expect(find.text('Collection rate unavailable'), findsOneWidget);
  });
}
