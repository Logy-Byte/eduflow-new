import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/core/hierarchy_adapter.dart';
import 'package:eduflow_app/core/tier_theme.dart';
import 'package:eduflow_app/widgets/dashboard_network_explorer.dart';

void main() {
  final wings = AcademicWing.operationalWings
      .map((wing) => WingLeadershipSummary(
          wing: wing,
          classCount: 2,
          studentCount: 3,
          facultyCount: 4,
          examCount: 0,
          slotCount: 5,
          classes: const []))
      .toList();
  for (final width in [320.0, 1200.0]) {
    testWidgets('network detail and wing tree geometry at $width', (t) async {
      t.view.physicalSize = Size(width, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final chosen = <TierLevel>[], chosenWings = <AcademicWing>[];
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: SingleChildScrollView(
                  child: DashboardNetworkExplorer(
                      activeTier: TierLevel.organization,
                      canSelect: (tier) =>
                          tier != TierLevel.platform &&
                          tier != TierLevel.students,
                      onTierSelected: chosen.add,
                      wings: wings,
                      onWingSelected: chosenWings.add,
                      onInstitutionSelected: () {})))));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Network details'));
      await t.pumpAndSettle();
      Finder tier(TierLevel tier) =>
          find.byKey(ValueKey('network-detail-' + tier.name));
      final platform = t.getRect(tier(TierLevel.platform)),
          org = t.getRect(tier(TierLevel.organization)),
          campus = t.getRect(tier(TierLevel.campusLeadership)),
          faculty = t.getRect(tier(TierLevel.faculty)),
          schedule = t.getRect(tier(TierLevel.classesTimetables)),
          students = t.getRect(tier(TierLevel.students)),
          staff = t.getRect(tier(TierLevel.staffOps)),
          services = t.getRect(tier(TierLevel.studentServices));
      expect(platform.bottom, lessThan(org.top));
      expect(org.bottom, lessThan(campus.top));
      expect(campus.bottom, lessThan(faculty.top));
      expect(staff.top, greaterThan(faculty.bottom));
      expect(services.top, greaterThan(students.bottom));
      if (width > 1000) {
        expect(faculty.top, closeTo(schedule.top, 1));
        expect(schedule.top, closeTo(students.top, 1));
        expect(faculty.left, lessThan(schedule.left));
      } else {
        expect(faculty.left, greaterThan(campus.left));
        expect(schedule.top, greaterThan(staff.bottom));
      }
      expect(t.widget<InkWell>(tier(TierLevel.students)).onTap, isNull);
      final connectors = find.descendant(
          of: find.byKey(const ValueKey('network-inline-panel')),
          matching: find.byType(CustomPaint));
      expect(connectors, findsWidgets);
      await t.ensureVisible(find.byKey(const ValueKey('network-inline-close')));
      await t.tap(find.byKey(const ValueKey('network-inline-close')));
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Explore wings'));
      await t.tap(find.text('Explore wings'));
      await t.pumpAndSettle();
      expect(find.text('3 students'), findsNothing);
      expect(find.text('2 classes'), findsNWidgets(wings.length));
      final target =
          find.byKey(ValueKey('network-wing-' + wings.first.wing.name));
      await t.ensureVisible(target);
      await t.tap(target);
      expect(chosenWings, [wings.first.wing]);
      expect(t.takeException(), isNull);
    });
  }
}
