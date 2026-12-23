import 'package:eduflow_app/widgets/rounded_expandable_search.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final reduced in [false, true]) {
    testWidgets('shared search expands, filters and clears, reduced=$reduced',
        (tester) async {
      final controller = TextEditingController();
      final values = <String>[];
      final states = <bool>[];
      const fieldKey = ValueKey('directory-query');
      await tester.pumpWidget(MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
          child: child!,
        ),
        home: Scaffold(
            body: Center(
                child: SizedBox(
          width: 280,
          child: RoundedExpandableSearch(
            controller: controller,
            fieldKey: fieldKey,
            tooltip: 'Find student',
            hintText: 'Search students',
            onChanged: values.add,
            onExpansionChanged: states.add,
          ),
        ))),
      ));
      final outer = find.byType(RoundedExpandableSearch);
      final start = tester.getSize(find.byType(AnimatedContainer)).width;
      expect(start, closeTo(48, .01));
      await tester.tap(find.byTooltip('Find student'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      final middle = tester.getSize(find.byType(AnimatedContainer)).width;
      if (reduced)
        expect(middle, closeTo(280, .01));
      else {
        expect(middle, greaterThan(start));
        expect(middle, lessThan(280));
      }
      await tester.pumpAndSettle();
      expect(tester.getSize(outer).width, closeTo(280, .01));
      expect(find.byTooltip('Clear search'), findsNothing);
      await tester.enterText(find.byKey(fieldKey), 'Asha');
      await tester.pumpAndSettle();
      expect(values.last, 'Asha');
      expect(controller.text, 'Asha');
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Clear search'), findsNothing);
      expect(find.byKey(fieldKey), findsOneWidget);
      await tester.tap(find.byTooltip('Collapse search'));
      await tester.pumpAndSettle();
      expect(controller.text, isEmpty);
      expect(values.last, isEmpty);
      expect(states, [true, false]);
      expect(find.byTooltip('Find student'), findsOneWidget);
      expect(tester.getSize(find.byType(AnimatedContainer)).width,
          closeTo(48, .01));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    });
  }
}
