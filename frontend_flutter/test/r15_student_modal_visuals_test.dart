import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/widgets/eduflow_form_sheet.dart';
import 'package:eduflow_app/widgets/student_registration_wizard.dart';
import 'package:eduflow_app/widgets/student_form_controls.dart';
import 'package:eduflow_app/widgets/eduflow_thin_scrollbar.dart';

void main() {
  for (final width in [320.0, 900.0]) {
    testWidgets(
        'shared form surface ${width.toInt()} compact/desktop and 2px actual scrollbar',
        (t) async {
      t.view.physicalSize = Size(width, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Builder(
                  builder: (context) => FilledButton(
                      onPressed: () => showEduFlowModal<void>(
                          context: context,
                          builder: (_) => EduFlowFormSheet(
                              title: 'Test form',
                              icon: Icons.person_outline,
                              body: Column(children: [
                                for (var i = 0; i < 30; i++)
                                  SizedBox(height: 50, child: Text('Row $i'))
                              ]))),
                      child: const Text('Open'))))));
      await t.tap(find.text('Open'));
      await t.pumpAndSettle();
      final surface = t.widget<Container>(
          find.byKey(const ValueKey('eduflow-form-surface')));
      final box = surface.decoration as BoxDecoration;
      expect(box.borderRadius,
          width < 640 ? BorderRadius.zero : BorderRadius.circular(10));
      if (width < 640) expect(box.boxShadow, isEmpty);
      final scrollbar = t.widget<RawScrollbar>(find.byType(RawScrollbar));
      expect(scrollbar.thickness, 2);
      expect(scrollbar.controller!.hasClients, true);
      expect(find.byType(EduFlowThinScrollbar), findsOneWidget);
      final closeFinder = find
          .byWidgetPredicate((w) => w is IconButton && w.tooltip == 'Close');
      final close = t.widget<IconButton>(closeFinder);
      expect(close.style?.shape?.resolve({}), const CircleBorder());
      expect(t.getSize(closeFinder).width, greaterThanOrEqualTo(48));
      await t.drag(find.byType(SingleChildScrollView), const Offset(0, -180));
      await t.pumpAndSettle();
      expect(scrollbar.controller!.offset, greaterThan(0));
      await t.tap(find.byTooltip('Close'));
      await t.pumpAndSettle();
      expect(find.text('Test form'), findsNothing);
      expect(t.takeException(), isNull);
    });
  }
  testWidgets(
      'registration shows connected steps without generic banner and required validation stays',
      (t) async {
    t.view.physicalSize = const Size(320, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (context) => FilledButton(
                    onPressed: () =>
                        showStudentRegistrationWizard(context, classes: []),
                    child: const Text('Open'))))));
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    final line = find.byKey(const ValueKey('student-step-connector'));
    expect(line, findsOneWidget);
    final rect = t.getRect(line);
    expect(rect.height, 2);
    final left = t.getRect(find.byIcon(Icons.person_add_alt_1_rounded));
    final right = t.getRect(find.byIcon(Icons.school_rounded));
    expect(rect.left, closeTo(left.center.dx, 1));
    expect(rect.right, closeTo(right.center.dx, 1));
    expect(rect.center.dy, closeTo(left.center.dy, 1));
    expect(find.textContaining('Complete the required fields'), findsNothing);
    expect(find.textContaining('Register student profile & login first'),
        findsNothing);
    expect(
        find.byWidgetPredicate((w) =>
            w is StudentFormLabel &&
            w.text == 'Student Full Name' &&
            w.required),
        findsOneWidget);
    expect(
        t
            .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Save Student & Next'))
            .onPressed,
        isNull);
    expect(t.takeException(), isNull);
  });
}
