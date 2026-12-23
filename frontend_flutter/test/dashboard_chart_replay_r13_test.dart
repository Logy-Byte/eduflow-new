import 'package:eduflow_app/core/hierarchy_adapter.dart';
import 'package:eduflow_app/widgets/dashboard_visualizations.dart';
import 'package:flutter/gestures.dart';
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
    testWidgets('actual jar and replay, reduced=$reduced', (t) async {
      final width = reduced ? 390.0 : 320.0;
      t.view.physicalSize = Size(width, 820);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final nav = <int>[];
      await t.pumpWidget(MaterialApp(
          theme: reduced ? ThemeData.dark() : ThemeData.light(),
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
            timetable: const [
              {'day_of_week': 0, 'period_number': 1},
              {'day_of_week': 1, 'period_number': 2},
            ],
            exams: const [
              {'start_date': '2026-09-17', 'name': 'Science exam'}
            ],
            calendarMonth: DateTime(2026, 9),
            onNavigate: nav.add,
          )))));
      final gauge = find.byKey(const ValueKey('attendance-speedometer'));
      final fee = find.byKey(const ValueKey('fee-liquid-progress'));
      final pie = find.byKey(const ValueKey('student-distribution-pie'));
      final enrollment = find.byKey(const ValueKey('class-enrollment-chart'));
      dynamic painter(Finder finder) => t.widget<CustomPaint>(finder).painter;
      await t.pumpAndSettle();
      await t.tap(gauge);
      await t.pump();
      expect(painter(gauge).value, reduced ? 75 : lessThan(75));
      await t.pumpAndSettle();
      expect(painter(gauge).value, 75);

      await t.ensureVisible(fee);
      await t.pumpAndSettle();
      final size = t.getSize(fee);
      expect(size.height, greaterThan(size.width));
      expect(painter(fee).rate, 63);
      expect(painter(fee).progress, 1);
      final point = t.getTopLeft(fee) + const Offset(60, 120);
      await t.tapAt(point);
      await t.pump(const Duration(milliseconds: 90));
      if (!reduced) {
        expect(painter(fee).origin, const Offset(60, 120));
        expect(painter(fee).ripple, lessThan(1));
      } else {
        expect(painter(fee).wave, 0);
        expect(painter(fee).ripple, 1);
      }
      // A hover interacts at the actual pointer position, not the center.
      final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(2, 2));
      await t.pump(const Duration(milliseconds: 800));
      final hoverPoint = t.getTopLeft(fee) + const Offset(91, 125);
      await mouse.moveTo(hoverPoint);
      await t.pump(const Duration(milliseconds: 90));
      expect(painter(fee).origin, reduced ? isNull : const Offset(91, 125));
      await mouse.removePointer();
      await t.pumpAndSettle();
      if (!reduced) {
        showDialog<void>(
            context: t.element(fee),
            builder: (_) => const AlertDialog(content: Text('Covered')));
        await t.pumpAndSettle();
        expect(painter(fee).wave, 0);
        Navigator.of(t.element(find.text('Covered'))).pop();
        await t.pumpAndSettle();
      }

      await t.ensureVisible(pie);
      await t.pumpAndSettle();
      await t.tap(pie);
      await t.pump();
      expect(painter(pie).progress, reduced ? 1 : lessThan(1));
      await t.pumpAndSettle();
      expect(painter(pie).progress, 1);
      await t.ensureVisible(enrollment);
      await t.pumpAndSettle();
      await t.tap(enrollment);
      await t.pump();
      expect(painter(enrollment).progress, reduced ? 1 : lessThan(1));
      await t.pumpAndSettle();
      expect(painter(enrollment).progress, 1);

      final slot = find.byTooltip('Mon, period 1: 1 slots');
      await t.ensureVisible(slot);
      await t.pumpAndSettle();
      Color? shade(Finder cell) => (t
              .widget<Container>(find
                  .descendant(of: cell, matching: find.byType(Container))
                  .first)
              .decoration as BoxDecoration)
          .color;
      final slotShade = shade(slot);
      await t.tap(slot);
      await t.pump();
      expect(shade(slot), reduced ? slotShade : isNot(slotShade));
      await t.pumpAndSettle();
      expect(shade(slot), slotShade);
      await t.ensureVisible(find.byTooltip('Open timetable'));
      await t.tap(find.byTooltip('Open timetable'));
      expect(nav.last, 4);

      final date = find.byTooltip('Sep 17: 1 loaded items');
      await t.ensureVisible(date);
      await t.pumpAndSettle();
      final dateShade = shade(date);
      expect(find.text('Science exam'), findsNothing);
      await t.tap(date);
      await t.pump();
      expect(shade(date), reduced ? dateShade : isNot(dateShade));
      expect(find.text('Science exam'), findsOneWidget);
      await t.pumpAndSettle();
      expect(shade(date), dateShade);
      expect(t.takeException(), isNull);
    });
  }
}
