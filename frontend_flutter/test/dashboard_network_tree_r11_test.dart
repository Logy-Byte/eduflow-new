import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/core/tier_theme.dart';
import 'package:eduflow_app/widgets/dashboard_network_map.dart';

void main() {
  for (final width in [320.0, 390.0, 768.0, 1280.0]) {
    testWidgets('tree branches and aligns at $width', (t) async {
      t.view.physicalSize = Size(width, 820);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
          home: MediaQuery(
              data: MediaQueryData(
                  size: Size(width, 820), disableAnimations: true),
              child: Scaffold(
                  body: SingleChildScrollView(
                      child: DashboardNetworkMap(
                          activeTier: TierLevel.organization,
                          canSelect: (_) => true,
                          onTierSelected: (_) {},
                          onDetails: () {}))))));
      await t.pumpAndSettle();
      Offset pos(TierLevel tier) => t.getCenter(find.text(tier.title));
      final platform = pos(TierLevel.platform),
          org = pos(TierLevel.organization),
          campus = pos(TierLevel.campusLeadership),
          faculty = pos(TierLevel.faculty),
          schedule = pos(TierLevel.classesTimetables),
          student = pos(TierLevel.students),
          staff = pos(TierLevel.staffOps),
          service = pos(TierLevel.studentServices);
      if (width >= 768) {
        expect(platform.dx, lessThan(org.dx));
        expect(org.dx, lessThan(campus.dx));
        expect(campus.dx, lessThan(faculty.dx));
        expect(faculty.dx, closeTo(schedule.dx, .5));
        expect(schedule.dx, closeTo(student.dx, .5));
        expect(faculty.dy, lessThan(schedule.dy));
        expect(schedule.dy, lessThan(student.dy));
        expect(faculty.dx, lessThan(staff.dx));
        expect(student.dx, lessThan(service.dx));
      } else {
        expect(platform.dy, lessThan(org.dy));
        expect(org.dy, lessThan(campus.dy));
        expect(campus.dy, lessThan(faculty.dy));
        expect(faculty.dx, lessThan(schedule.dx));
        expect(schedule.dx, lessThan(student.dx));
        expect(faculty.dy, closeTo(schedule.dy, .5));
        expect(student.dy, closeTo(schedule.dy, .5));
        expect(faculty.dx, closeTo(staff.dx, .5));
        expect(student.dx, closeTo(service.dx, .5));
        expect(staff.dy, greaterThan(faculty.dy));
        expect(service.dy, greaterThan(student.dy));
      }
      expect(t.takeException(), isNull);
    });
  }
}
