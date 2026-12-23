import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/core/tier_theme.dart';
import 'package:eduflow_app/widgets/tier_architecture_widgets.dart';

void main() {
  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets('tier architecture stays usable at $width with large text',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 820);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      TierLevel? selection;
      await tester.pumpWidget(MaterialApp(
        theme: ThemeData.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(1.3),
              disableAnimations: true),
          child: child!,
        ),
        home: Scaffold(
            body: SingleChildScrollView(
                child: Padding(
          padding: const EdgeInsets.all(12),
          child: TierArchitectureBanner(
            activeTier: TierLevel.faculty,
            organizationName: 'Greenwood Academy and Education Group',
            institutionType: 'k12_school',
            facultyCount: 125,
            crossWingCount: 36,
            onTierSelected: (tier) => selection = tier,
          ),
        ))),
      ));
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('explore-8-tiers-btn')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('8-Tier Live Architecture Explorer'), findsOneWidget);
      await tester.tap(find.text('Platform').last);
      await tester.pumpAndSettle();
      expect(selection, TierLevel.platform);
    });
  }
}
