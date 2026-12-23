import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/core/tier_theme.dart';
import 'package:eduflow_app/widgets/dashboard_network_map.dart';

void main() {
  for (final width in [320.0, 390.0, 768.0, 1280.0]) {
    for (final dark in [false, true]) {
      testWidgets(
          'network motion fits $width ${dark ? 'dark' : 'light'} and navigation stays permissioned',
          (t) async {
        t.view.physicalSize = Size(width, 820);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final selected = <TierLevel>[];
        var details = 0, wings = 0;
        await t.pumpWidget(MaterialApp(
            theme: dark ? ThemeData.dark() : ThemeData.light(),
            home: Scaffold(
                body: SingleChildScrollView(
                    child: DashboardNetworkMap(
                        activeTier: TierLevel.organization,
                        canSelect: (tier) => tier != TierLevel.platform,
                        onTierSelected: selected.add,
                        onDetails: () => details++,
                        onWings: () => wings++)))));
        await t.pump(const Duration(milliseconds: 120));
        final before = t.getTopLeft(find.text('Services'));
        await t.pump(const Duration(milliseconds: 900));
        final after = t.getTopLeft(find.text('Services'));
        expect(before, isNot(after));
        await t.pumpAndSettle();
        for (final tier in TierLevel.values)
          expect(find.text(tier.title), findsOneWidget);
        await t.tap(find.text('Platform'));
        expect(selected, isEmpty);
        await t.tap(find.text('Faculty'));
        expect(selected, [TierLevel.faculty]);
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('Network details'));
        expect(details, 1);
        await t.pumpAndSettle();
        await t.tap(find.text('Explore wings'));
        expect(wings, 1);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox());
      });
    }
  }
  testWidgets(
      'reduced motion stays static, optional wings absent, callbacks still immediate',
      (t) async {
    var selected = 0;
    await t.pumpWidget(MaterialApp(
        home: MediaQuery(
            data: const MediaQueryData(
                size: Size(320, 800), disableAnimations: true),
            child: Scaffold(
                body: SingleChildScrollView(
                    child: DashboardNetworkMap(
                        activeTier: TierLevel.students,
                        canSelect: (_) => true,
                        onTierSelected: (_) => selected++,
                        onDetails: () {}))))));
    await t.pumpAndSettle();
    final before = t.getTopLeft(find.text('Students'));
    await t.pump(const Duration(milliseconds: 500));
    expect(t.getTopLeft(find.text('Students')), before);
    expect(find.text('Explore wings'), findsNothing);
    await t.tap(find.text('Students'));
    expect(selected, 1);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });
}
