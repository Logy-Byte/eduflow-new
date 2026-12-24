import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/academic_page.dart';
import 'package:eduflow_app/widgets/eduflow_ui_components.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('desktop academic detail groups facts and keeps actions compact',
      (t) async {
    t.view.physicalSize = const Size(1280, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var tapped = false;
    await t.pumpWidget(MaterialApp(
        theme: AppConstants.lightTheme,
        home: AcademicPage(title: 'Sample submission', children: [
          const AcademicFact('Submission', 'Submitted offline'),
          const AcademicFact('Grade status', '17 of 20'),
          const AcademicFact('Feedback', 'Sample feedback'),
          FilledButton(
              onPressed: () => tapped = true,
              child: const Text('Change grade')),
        ])));
    await t.pumpAndSettle();
    final button = find.widgetWithText(FilledButton, 'Change grade');
    expect(t.getRect(button).width, lessThan(260));
    expect(t.getRect(button).right, greaterThan(950));
    expect(
        find.ancestor(
            of: find.text('17 of 20'), matching: find.byType(EduFlowCard)),
        findsOneWidget);
    await t.tap(button);
    expect(tapped, isTrue);
    final shape =
        AppConstants.lightTheme.dialogTheme.shape as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.circular(10));
    expect(t.takeException(), isNull);
  });

  for (final width in [320.0, 1280.0]) {
    testWidgets(
        'optional selector label and visible hint never overlap at $width',
        (t) async {
      t.view.physicalSize = Size(width, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      String? value;
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Center(
                  child: SizedBox(
                      width: 260,
                      child: StatefulBuilder(
                          builder: (_, set) => EduFlowSearchSelect<String>(
                                key: const ValueKey('test-selector'),
                                value: value,
                                onChanged: (v) => set(() => value = v),
                                decoration: const InputDecoration(
                                    labelText: 'Gender (optional)',
                                    border: OutlineInputBorder()),
                                hint: const Text('Select gender'),
                                items: const [
                                  DropdownMenuItem(
                                      value: 'female', child: Text('Female')),
                                  DropdownMenuItem(
                                      value: 'other', child: Text('Other'))
                                ],
                              )))))));
      await t.pumpAndSettle();
      final label = find.text('Gender (optional)');
      final hint = find.text('Select gender');
      expect(t.widget<InputDecorator>(find.byType(InputDecorator)).isEmpty,
          isFalse);
      expect(t.getRect(label).bottom, lessThan(t.getRect(hint).top));
      await t.tap(hint);
      await t.pumpAndSettle();
      await t.tap(find.text('Female').last);
      await t.pumpAndSettle();
      expect(value, 'female');
      expect(find.text('Select gender'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
}
