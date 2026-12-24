import 'dart:async';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/widgets/theme_mode_reveal.dart';

void main() {
  for (final width in [320.0, 390.0, 430.0, 1200.0]) {
    testWidgets('touch-origin organic reveal expands and retracts at $width',
        (t) async {
      t.view.physicalSize = Size(width, 840);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawPaint(Paint()..color = Colors.white);
      final pic = recorder.endRecording();
      var dark = false;
      var toggles = 0;
      var captures = 0;
      await t.pumpWidget(StatefulBuilder(builder: (_, update) {
        return ThemeModeReveal(
          dark: dark,
          captureImage: (_, __) async {
            captures++;
            return pic.toImageSync(8, 8);
          },
          builder: (_, revealing) => MaterialApp(
            theme: ThemeData.light(),
            darkTheme: ThemeData.dark(),
            themeMode: dark ? ThemeMode.dark : ThemeMode.light,
            themeAnimationDuration: Duration.zero,
            home: Scaffold(
                body: Align(
              alignment: Alignment.topRight,
              child: ThemeRevealTrigger(
                onActivate: () => update(() {
                  dark = !dark;
                  toggles++;
                }),
                builder: (_, activate) => IconButton(
                  key: const Key('toggle'),
                  icon: const Icon(Icons.dark_mode),
                  onPressed: activate,
                ),
              ),
            )),
          ),
        );
      }));
      final toggle = find.byKey(const Key('toggle'));
      final overlay = find.byKey(const ValueKey('theme-reveal-overlay'));
      final origin = t.getCenter(toggle) + const Offset(5, 5);
      Future<ThemeRevealMaskPainter> start() async {
        await t.tapAt(origin);
        for (var i = 0; i < 6 && overlay.evaluate().isEmpty; i++) {
          await t.pump(const Duration(milliseconds: 16));
        }
        await t.pump(const Duration(milliseconds: 80));
        expect(overlay, findsOneWidget);
        return t.widget<CustomPaint>(overlay).painter!
            as ThemeRevealMaskPainter;
      }

      final expanded = await start();
      expect(dark, isTrue);
      expect(expanded.expanding, isTrue);
      expect(expanded.origin, origin);
      final size = Size(width, 840);
      expect(expanded.radiusAt(size, 0), 0);
      for (final corner in [
        Offset.zero,
        Offset(width, 0),
        const Offset(0, 840),
        Offset(width, 840)
      ]) {
        expect(expanded.circle(size, 1).contains(corner), isTrue);
      }
      await t.pumpAndSettle();
      expect(overlay, findsNothing);
      final retracted = await start();
      expect(dark, isFalse);
      expect(retracted.expanding, isFalse);
      expect(retracted.origin, origin);
      expect(retracted.radiusAt(size, 1), 0);
      await t.pumpAndSettle();
      expect(overlay, findsNothing);
      expect(toggles, 2);
      expect(captures, 2);
      pic.dispose();
    });
  }
  testWidgets('reduced motion toggles immediately with no capture', (t) async {
    var dark = false;
    await t.pumpWidget(StatefulBuilder(
        builder: (_, setState) => ThemeModeReveal(
              dark: dark,
              captureImage: (_, __) =>
                  throw StateError('Must not capture reduced motion'),
              builder: (_, __) => MaterialApp(
                  home: MediaQuery(
                data: const MediaQueryData(disableAnimations: true),
                child: Scaffold(
                    body: ThemeRevealTrigger(
                  onActivate: () => setState(() => dark = !dark),
                  builder: (_, activate) => TextButton(
                      onPressed: activate, child: const Text('Toggle')),
                )),
              )),
            )));
    await t.tap(find.text('Toggle'));
    await t.pumpAndSettle();
    expect(dark, isTrue);
    expect(find.byKey(const ValueKey('theme-reveal-overlay')), findsNothing);
  });
  testWidgets('slow capture never blocks theme action or next control',
      (t) async {
    var dark = false;
    var tapped = 0;
    final never = Completer<ui.Image>();
    await t.pumpWidget(StatefulBuilder(
        builder: (_, update) => ThemeModeReveal(
              dark: dark,
              captureImage: (_, __) => never.future,
              builder: (_, __) => MaterialApp(
                  home: Scaffold(
                      body: Column(children: [
                ThemeRevealTrigger(
                    onActivate: () => update(() => dark = !dark),
                    builder: (_, activate) => TextButton(
                        onPressed: activate, child: const Text('Theme'))),
                TextButton(
                    onPressed: () => tapped++,
                    child: const Text('Other action')),
              ]))),
            )));
    await t.tap(find.text('Theme'));
    await t
        .pump(ThemeModeReveal.captureBudget + const Duration(milliseconds: 5));
    expect(dark, isTrue);
    await t.tap(find.text('Other action'));
    expect(tapped, 1);
    expect(find.byKey(const ValueKey('theme-reveal-overlay')), findsNothing);
  });
}
