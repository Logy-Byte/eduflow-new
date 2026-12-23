import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/core/hierarchy_adapter.dart';
import 'package:eduflow_app/core/tier_theme.dart';
import 'package:eduflow_app/widgets/dashboard_network_explorer.dart';

void main() {
  const wings = [
    WingLeadershipSummary(
      wing: AcademicWing.primary,
      classCount: 7,
      studentCount: 110,
      facultyCount: 5,
      examCount: 0,
      slotCount: 18,
      classes: [],
    )
  ];
  for (final width in [320.0, 390.0, 1200.0]) {
    for (final reduced in [false, true]) {
      testWidgets('in-place panel lifecycle at $width reduced=$reduced',
          (t) async {
        t.view.physicalSize = Size(width, 820);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final tiers = <TierLevel>[];
        final selectedWings = <AcademicWing>[];
        var organizations = 0;
        await t.pumpWidget(MaterialApp(
          theme: reduced ? ThemeData.dark() : ThemeData.light(),
          home: MediaQuery(
            data: MediaQueryData(
                size: Size(width, 820),
                disableAnimations: reduced,
                textScaler: TextScaler.linear(reduced ? 1.3 : 1)),
            child: Scaffold(
                body: SingleChildScrollView(
              child: DashboardNetworkExplorer(
                activeTier: TierLevel.organization,
                canSelect: (tier) => tier != TierLevel.platform,
                onTierSelected: tiers.add,
                wings: wings,
                organizationName: 'Real campus',
                classCount: 7,
                onWingSelected: selectedWings.add,
                onInstitutionSelected: () => organizations++,
              ),
            )),
          ),
        ));
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('Network details'));
        await t.pumpAndSettle();
        expect(
            find.byKey(const ValueKey('network-inline-panel')), findsOneWidget);
        expect(find.byType(ModalBarrier), findsOneWidget);
        expect(find.text('Campus network'), findsOneWidget);
        expect(find.text('Workspace hierarchy · Real campus'), findsOneWidget);
        final denied = find.byKey(const ValueKey('network-detail-platform'));
        expect(t.widget<InkWell>(denied).onTap, isNull);
        final faculty = find.byKey(const ValueKey('network-detail-faculty'));
        await t.ensureVisible(faculty);
        await t.tap(faculty);
        expect(tiers, [TierLevel.faculty]);
        final close = find.byKey(const ValueKey('network-inline-close'));
        await t.ensureVisible(close);
        await t.tap(close);
        await t.pumpAndSettle();
        expect(
            find.byKey(const ValueKey('network-inline-panel')), findsNothing);
        await t.ensureVisible(find.text('Explore wings'));
        await t.tap(find.text('Explore wings'));
        await t.pumpAndSettle();
        expect(find.text('7 classes'), findsOneWidget);
        expect(find.text('110 students'), findsOneWidget);
        final wing = find.byKey(const ValueKey('network-wing-primary'));
        await t.ensureVisible(wing);
        await t.tap(wing);
        expect(selectedWings, [AcademicWing.primary]);
        final model = find.byKey(const ValueKey('network-model-college'));
        await t.ensureVisible(model);
        await t.tap(model);
        expect(organizations, 1);
        await t.ensureVisible(close);
        await t.tap(close);
        await t.pumpAndSettle();
        expect(
            find.byKey(const ValueKey('network-inline-panel')), findsNothing);
        await t.ensureVisible(find.byTooltip('Network details'));
        await t.tap(find.byTooltip('Network details'));
        await t.pumpAndSettle();
        expect(
            find.byKey(const ValueKey('network-inline-panel')), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      });
    }
  }
}
