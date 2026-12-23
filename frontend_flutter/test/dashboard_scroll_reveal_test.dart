import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/widgets/dashboard_scroll_reveal.dart';

void main() {
  testWidgets(
      'offscreen reveal animates once when scrolling and honors reduced motion',
      (t) async {
    t.view.physicalSize = const Size(320, 600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final controller = ScrollController();
    addTearDown(controller.dispose);
    Widget app({bool reduced = false}) => MaterialApp(
        home: MediaQuery(
            data: MediaQueryData(
                size: const Size(320, 600), disableAnimations: reduced),
            child: Scaffold(
                body: SingleChildScrollView(
                    controller: controller,
                    child: const Column(children: [
                      SizedBox(height: 1000),
                      DashboardScrollReveal(
                          child:
                              SizedBox(height: 200, child: Text('Reveal me'))),
                      SizedBox(height: 500),
                    ])))));
    Finder opacity = find.descendant(
        of: find.byType(DashboardScrollReveal), matching: find.byType(Opacity));
    await t.pumpWidget(app());
    await t.pumpAndSettle();
    expect(t.widget<Opacity>(opacity).opacity, closeTo(.66, .01));
    controller.jumpTo(850);
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 100));
    expect(t.widget<Opacity>(opacity).opacity, greaterThan(.66));
    await t.pumpAndSettle();
    expect(t.widget<Opacity>(opacity).opacity, 1);
    controller.jumpTo(0);
    await t.pumpAndSettle();
    expect(t.widget<Opacity>(opacity).opacity, 1);
    await t.pumpWidget(app(reduced: true));
    await t.pumpAndSettle();
    expect(t.widget<Opacity>(opacity).opacity, 1);
    expect(t.takeException(), isNull);
  });
}
