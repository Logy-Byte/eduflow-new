import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/widgets/eduflow_ui_components.dart';

void main() {
  testWidgets('long status badges wrap within compact directory width',
      (t) async {
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Center(
                child: SizedBox(
                    width: 130,
                    child: EduFlowStatusBadge(
                        label: 'Reserved for academic reference only',
                        showArrow: true))))));
    expect(find.text('Reserved for academic reference only'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  for (final width in [320.0, 390.0, 1200.0]) {
    for (final dark in [false, true]) {
      testWidgets('shared filter can clear to All $width dark=$dark',
          (t) async {
        t.view.physicalSize = Size(width, 800);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        int? selected = 1;
        var calls = 0;
        await t.pumpWidget(MaterialApp(
            theme: dark ? AppConstants.darkTheme : AppConstants.lightTheme,
            home: Scaffold(
                body: StatefulBuilder(
                    builder: (c, set) => Center(
                        child: EduFlowFilterMenu<int?>(
                            items: const [null, 1, 2],
                            selectedItem: selected,
                            prefix: 'Class',
                            labelBuilder: (x) =>
                                x == null ? 'All classes' : 'Grade $x',
                            onSelected: (x) => set(() {
                                  selected = x;
                                  calls++;
                                })))))));
        expect(find.text('Class: Grade 1'), findsOneWidget);
        await t.tap(find.byTooltip('Filter by Class'));
        await t.pumpAndSettle();
        await t.tap(find.text('All classes'));
        await t.pumpAndSettle();
        expect(selected, isNull);
        expect(calls, 1);
        expect(find.text('Class: All classes'), findsOneWidget);
        await t.tap(find.byTooltip('Filter by Class'));
        await t.pumpAndSettle();
        await t.tap(find.text('Grade 2'));
        await t.pumpAndSettle();
        expect(selected, 2);
        expect(calls, 2);
        await t.tap(find.byTooltip('Filter by Class'));
        await t.pumpAndSettle();
        await t.tapAt(const Offset(5, 5));
        await t.pumpAndSettle();
        expect(selected, 2);
        expect(calls, 2);
        expect(t.takeException(), isNull);
      });
    }
  }
}
