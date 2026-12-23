import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/screens/welcome_screen.dart';
import 'package:eduflow_app/widgets/eduflow_motion.dart';
import 'package:eduflow_app/widgets/eduflow_ui_components.dart';

void main() {
  for (final brightness in Brightness.values) {
    for (final width in [320.0, 390.0, 600.0]) {
      testWidgets('welcome $brightness width $width retains actions',
          (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        var actions = 0;
        await tester.pumpWidget(MaterialApp(
          theme: AppConstants.themeFor(AppConstants.primaryIndigo, brightness),
          home: WelcomeScreen(onContinue: () => actions++),
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Welcome to EduFlow'), findsOneWidget);
        await tester.ensureVisible(find.text('Get Started  ›'));
        await tester.tap(find.text('Get Started  ›'));
        await tester.ensureVisible(find.text('Skip for now'));
        await tester.tap(find.text('Skip for now'));
        expect(actions, 2);
      });
    }
  }
  testWidgets('navigation motion does not discard mounted child state',
      (tester) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    Widget app(int identity) => MaterialApp(
          home: Scaffold(
              body: EduFlowMotion(
            identity: identity,
            child: TextField(controller: controller),
          )),
        );
    await tester.pumpWidget(app(0));
    await tester.enterText(find.byType(TextField), 'keep me');
    await tester.pumpWidget(app(1));
    await tester.pumpAndSettle();
    expect(controller.text, 'keep me');
    expect(tester.takeException(), isNull);
  });
  testWidgets('solid button preserves disabled action and enabled callback',
      (tester) async {
    var calls = 0;
    await tester.pumpWidget(MaterialApp(
      theme: AppConstants.lightTheme,
      home: Scaffold(
          body: Column(children: [
        const EduFlowPillButton(label: 'Disabled'),
        EduFlowPillButton(label: 'Enabled', onPressed: () => calls++),
      ])),
    ));
    await tester.tap(find.text('Disabled'), warnIfMissed: false);
    await tester.tap(find.text('Enabled'));
    expect(calls, 1);
  });

  testWidgets('navigation keeps the full viewport covered during transition',
      (tester) async {
    final target = const ValueKey('fixed-screen');
    for (final brightness in Brightness.values) {
      Widget app(int identity) => MaterialApp(
            theme:
                AppConstants.themeFor(AppConstants.primaryIndigo, brightness),
            home: Scaffold(
                body: EduFlowMotion(
              identity: identity,
              child: SizedBox.expand(
                  key: target, child: const ColoredBox(color: Colors.blue)),
            )),
          );
      await tester.pumpWidget(app(0));
      final initial = tester.getRect(find.byKey(target));
      await tester.pumpWidget(app(1));
      await tester.pump(const Duration(milliseconds: 45));
      expect(tester.getRect(find.byKey(target)), initial);
      expect(
          tester
              .widget<FadeTransition>(find.descendant(
                  of: find.byType(EduFlowMotion),
                  matching: find.byType(FadeTransition)))
              .opacity
              .value,
          greaterThanOrEqualTo(.92));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byKey(target)), initial);
    }
  });
}
