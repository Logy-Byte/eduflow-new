import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:eduflow_app/widgets/dashboard_class_trend.dart';

Future<void> _mount(WidgetTester t, double width, bool reduced,
    {bool settle = true}) async {
  t.view.physicalSize = Size(width, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await http.runWithClient(() async {
    await t.pumpWidget(MaterialApp(
      theme: width > 900 ? ThemeData.dark() : ThemeData.light(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
        child: child!,
      ),
      home: const Scaffold(
          body: SingleChildScrollView(
        child: DashboardClassTrend(classes: [
          {'id': 1, 'name': 'Class A'}
        ]),
      )),
    ));
    if (settle) {
      await t.pumpAndSettle();
    } else {
      await t.pump();
      await t.pump();
    }
  },
      () => MockClient((_) async => http.Response(
          jsonEncode({
            'attendance': {
              'recent_dates': List.generate(
                  5,
                  (i) => {
                        'date': '2026-12-0${i + 1}',
                        'present': 11 + i,
                        'absent': 2,
                        'late': 1,
                      })
            },
          }),
          200,
          headers: {'content-type': 'application/json'})));
}

dynamic _shape(WidgetTester t, Finder slider) =>
    SliderTheme.of(t.element(slider)).trackShape;

void main() {
  for (final reduced in [false, true]) {
    testWidgets(
        'first appearance demonstrates tether without changing latest date reduced=$reduced',
        (t) async {
      await _mount(t, 400, reduced, settle: false);
      final slider = find.byKey(const ValueKey('attendance-jelly-slider'));
      expect(slider, findsOneWidget);
      await t.pump(const Duration(milliseconds: 120));
      final dynamic shape = _shape(t, slider);
      expect(t.widget<Slider>(slider).value, 4);
      if (reduced) {
        expect(shape.recoil, 0);
      } else {
        expect(shape.anchorFraction, closeTo(.58, .01));
        expect(shape.recoil as double, greaterThan(.05));
      }
      await t.pumpAndSettle();
      expect((_shape(t, slider).recoil as double).abs(), lessThan(.02));
      expect(find.text('15 present'), findsOneWidget);
      final plot = find.byKey(const ValueKey('attendance-trend-plot'));
      dynamic painter() => t.widget<CustomPaint>(plot).painter;
      expect(painter().progress, 1);
      final rect = t.getRect(plot);
      await t.tapAt(Offset(rect.left + 14, rect.center.dy));
      await t.pump();
      await t.pump(const Duration(milliseconds: 50));
      expect(t.widget<Slider>(slider).value, 0);
      expect(find.text('11 present'), findsOneWidget);
      if (reduced) {
        expect(painter().progress, 1);
        expect(_shape(t, slider).recoil, 0);
      } else {
        expect(painter().progress, inExclusiveRange(0, 1));
        expect(_shape(t, slider).anchorFraction, 1);
      }
      await t.pumpAndSettle();
      expect(painter().progress, 1);
      final drag = await t.startGesture(Offset(rect.left + 14, rect.center.dy));
      await drag.moveTo(Offset(rect.left + 60, rect.center.dy));
      await t.pump();
      await drag.moveTo(Offset(rect.right - 14, rect.center.dy));
      await t.pump(const Duration(milliseconds: 50));
      expect(t.widget<Slider>(slider).value, 4);
      if (!reduced) {
        expect(painter().progress, lessThan(1));
        expect(_shape(t, slider).anchorFraction, lessThan(1));
      }
      await drag.up();
      await t.pumpAndSettle();
      expect(find.text('15 present'), findsOneWidget);
      expect(painter().progress, 1);
      expect(t.takeException(), isNull);
    });
  }
  for (final width in [320.0, 1280.0]) {
    for (final reduced in [false, true]) {
      testWidgets('elastic date selector $width reduced=$reduced', (t) async {
        await _mount(t, width, reduced);
        final slider = find.byKey(const ValueKey('attendance-jelly-slider'));
        expect(t.widget<Slider>(slider).value, 4);
        expect(find.text('15 present'), findsOneWidget);
        final rect = t.getRect(slider);
        expect(rect.height, greaterThanOrEqualTo(48));
        final gesture =
            await t.startGesture(Offset(rect.right - 22, rect.center.dy));
        await t.pump();
        await gesture.moveTo(Offset(rect.left + 22, rect.center.dy));
        await t.pump(const Duration(milliseconds: 100));
        expect(t.widget<Slider>(slider).value, 0);
        expect(find.text('11 present'), findsOneWidget);
        final dynamic shape = _shape(t, slider);
        expect(shape.recoil, reduced ? 0 : 1);
        if (!reduced) expect(shape.anchorFraction, 1);
        await gesture.up();
        await t.pump();
        await t.pump(const Duration(milliseconds: 100));
        final dynamic spring = _shape(t, slider);
        if (reduced) {
          expect(spring.recoil, 0);
        } else {
          expect((spring.recoil as double).abs(), lessThan(1));
          expect((spring.recoil as double).abs(), greaterThan(.005));
        }
        await t.pumpAndSettle();
        expect((_shape(t, slider).recoil as double).abs(), lessThan(.02));
        expect(t.widget<Slider>(slider).value, 0);
        // The native Slider retains date semantics and keyboard adjustment.
        final native = t.widget<Slider>(slider);
        expect(native.semanticFormatterCallback!(2), 'Dec 3');
        native.focusNode!.requestFocus();
        await t.pump();
        await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
        await t.pumpAndSettle();
        expect(t.widget<Slider>(slider).value, 1);
        expect(find.text('12 present'), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  }
}
