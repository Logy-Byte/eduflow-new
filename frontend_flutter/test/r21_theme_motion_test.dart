import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/appearance_card.dart';
import 'package:eduflow_app/widgets/theme_mode_reveal.dart';

final _toggle = find.byKey(const ValueKey('appearance-dark-toggle'));
final _overlay = find.byKey(const ValueKey('theme-reveal-overlay'));

Widget _appearanceHost(
  AuthProvider auth, {
  required Future<ui.Image> Function(RenderRepaintBoundary, double) capture,
  bool reducedMotion = false,
  bool accessibleNavigation = false,
}) =>
    ChangeNotifierProvider<AuthProvider>.value(
      value: auth,
      child: Consumer<AuthProvider>(
        builder: (_, a, __) => ThemeModeReveal(
          dark: a.isDarkMode,
          captureImage: capture,
          builder: (_, revealing) => MaterialApp(
            theme: AppConstants.themeFor(a.accent, Brightness.light),
            darkTheme: AppConstants.themeFor(a.accent, Brightness.dark),
            themeMode: a.isDarkMode ? ThemeMode.dark : ThemeMode.light,
            themeAnimationDuration:
                revealing ? Duration.zero : ThemeModeReveal.fallbackDuration,
            themeAnimationCurve: Curves.easeInOutCubic,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                disableAnimations: reducedMotion,
                accessibleNavigation: accessibleNavigation,
              ),
              child: child!,
            ),
            home: const Scaffold(
              body: SingleChildScrollView(child: AppearanceCard()),
            ),
          ),
        ),
      ),
    );

ui.Image _picture(Color color) {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawPaint(Paint()..color = color);
  final picture = recorder.endRecording();
  final image = picture.toImageSync(8, 8);
  picture.dispose();
  return image;
}

ThemeRevealMaskPainter _mask(WidgetTester t) =>
    t.widget<CustomPaint>(_overlay).painter! as ThemeRevealMaskPainter;

Color _background(WidgetTester t) =>
    Theme.of(t.element(find.byType(AppearanceCard))).scaffoldBackgroundColor;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final width in [320.0, 390.0, 1200.0]) {
    testWidgets('real appearance switch reveals for both directions at $width',
        (t) async {
      t.view.physicalSize = Size(width, 840);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final auth = AuthProvider();
      var captures = 0;
      await t.pumpWidget(_appearanceHost(
        auth,
        capture: (_, ratio) async {
          captures++;
          expect(ratio, lessThanOrEqualTo(.85));
          return _picture(auth.isDarkMode ? Colors.black : Colors.white);
        },
      ));
      for (final toDark in [true, false]) {
        await t.tap(_toggle);
        await t.pump();
        await t.pump();
        await t.pump(const Duration(milliseconds: 140));
        expect(auth.isDarkMode, toDark);
        expect(_overlay, findsOneWidget);
        final painter = _mask(t);
        expect(painter.expanding, toDark);
        final value1 = painter.progress.value;
        expect(value1, greaterThan(0));
        expect(value1, lessThan(1));
        final radius1 = painter.radiusAt(Size(width, 840), value1);
        await t.pump(const Duration(milliseconds: 220));
        expect(_overlay, findsOneWidget,
            reason: 'the 360 ms prior transition was too abrupt');
        final value2 = painter.progress.value;
        expect(value2, greaterThan(value1));
        expect(value2, lessThan(1));
        final radius2 = painter.radiusAt(Size(width, 840), value2);
        if (toDark) {
          expect(radius2, greaterThan(radius1));
        } else {
          expect(radius2, lessThan(radius1));
        }
        await t.pump(ThemeModeReveal.revealDuration);
        await t.pump();
        expect(_overlay, findsNothing);
        expect(Theme.of(t.element(find.byType(AppearanceCard))).brightness,
            toDark ? Brightness.dark : Brightness.light);
        expect(t.takeException(), isNull);
      }
      expect(captures, 2);
      await t.pumpAndSettle();
    });
  }

  testWidgets(
      'reversing during the reveal retains a composed frame and lands '
      'in the last requested theme', (t) async {
    t.view.physicalSize = const Size(390, 840);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final auth = AuthProvider();
    var captures = 0;
    await t.pumpWidget(_appearanceHost(
      auth,
      capture: (_, __) async {
        captures++;
        return _picture(captures == 1 ? Colors.white : Colors.grey);
      },
    ));
    await t.tap(_toggle);
    await t.pump();
    await t.pump();
    await t.pump(const Duration(milliseconds: 240));
    expect(auth.isDarkMode, isTrue);
    expect(_overlay, findsOneWidget);
    final first = _mask(t);
    expect(first.progress.value, inExclusiveRange(0, 1));

    // The actual switch remains interactive even while the overlay is drawn.
    await t.tap(_toggle);
    await t.pump();
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(auth.isDarkMode, isFalse);
    expect(captures, 2);
    expect(_overlay, findsOneWidget);
    final reverse = _mask(t);
    expect(reverse.expanding, isFalse);
    expect(reverse.image, isNot(same(first.image)));
    expect(reverse.progress.value, inExclusiveRange(0, 1));

    await t.pump(ThemeModeReveal.revealDuration);
    await t.pump();
    expect(_overlay, findsNothing);
    expect(Theme.of(t.element(find.byType(AppearanceCard))).brightness,
        Brightness.light);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'overlapping capture requests never lose a toggle or retain '
      'a stale picture', (t) async {
    final auth = AuthProvider();
    final delayed = Completer<ui.Image>();
    var requests = 0;
    await t.pumpWidget(_appearanceHost(auth, capture: (_, __) {
      requests++;
      return delayed.future;
    }));
    await t.tap(_toggle);
    await t.pump(const Duration(milliseconds: 10));
    expect(requests, 1);
    expect(auth.isDarkMode, isFalse);
    await t.tap(_toggle);
    await t.pump();
    expect(auth.isDarkMode, isFalse,
        reason: 'two taps must apply exactly two toggles');
    delayed.complete(_picture(Colors.white));
    await t.pumpAndSettle();
    expect(_overlay, findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('slow capture gracefully interpolates live theme, then settles',
      (t) async {
    final auth = AuthProvider();
    final never = Completer<ui.Image>();
    await t.pumpWidget(_appearanceHost(auth, capture: (_, __) => never.future));
    final light = _background(t);
    final dark = AppConstants.themeFor(auth.accent, Brightness.dark)
        .scaffoldBackgroundColor;
    await t.tap(_toggle);
    await t
        .pump(ThemeModeReveal.captureBudget + const Duration(milliseconds: 10));
    expect(auth.isDarkMode, isTrue);
    expect(_overlay, findsNothing);
    await t.pump();
    await t.pump(const Duration(milliseconds: 220));
    final intermediate = _background(t);
    expect(intermediate, isNot(light));
    expect(intermediate, isNot(dark));
    await t.pumpAndSettle();
    expect(_background(t), dark);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'a moderately slow raster capture still reveals rather than snaps',
      (t) async {
    final auth = AuthProvider();
    await t.pumpWidget(_appearanceHost(auth, capture: (_, __) async {
      await Future<void>.delayed(const Duration(milliseconds: 48));
      return _picture(Colors.white);
    }));
    await t.tap(_toggle);
    await t.pump(const Duration(milliseconds: 30));
    expect(auth.isDarkMode, isFalse);
    await t.pump(const Duration(milliseconds: 22));
    await t.pump();
    await t.pump(const Duration(milliseconds: 160));
    expect(auth.isDarkMode, isTrue);
    expect(_overlay, findsOneWidget);
    expect(_mask(t).progress.value, inExclusiveRange(0, 1));
    await t.pump(ThemeModeReveal.revealDuration);
    await t.pump();
    expect(_overlay, findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets(
      'another real appearance action interrupts the old picture '
      'without blocking input', (t) async {
    t.view.physicalSize = const Size(390, 840);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final auth = AuthProvider();
    await t.pumpWidget(_appearanceHost(
      auth,
      capture: (_, __) async => _picture(Colors.white),
    ));
    await t.tap(_toggle);
    await t.pump();
    await t.pump();
    await t.pump(const Duration(milliseconds: 170));
    expect(_overlay, findsOneWidget);
    final target = AppConstants.accentChoices[2];
    await t.tap(find.byKey(ValueKey('accent-${target.toARGB32()}')));
    await t.pump();
    expect(auth.accent, target);
    expect(auth.isDarkMode, isTrue);
    expect(_overlay, findsNothing);
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  for (final accessible in [true, false]) {
    testWidgets('accessibility skips capture and interpolation ($accessible)',
        (t) async {
      final auth = AuthProvider();
      var captures = 0;
      await t.pumpWidget(_appearanceHost(
        auth,
        reducedMotion: !accessible,
        accessibleNavigation: accessible,
        capture: (_, __) async {
          captures++;
          return _picture(Colors.white);
        },
      ));
      await t.tap(_toggle);
      expect(auth.isDarkMode, isTrue);
      await t.pump();
      expect(captures, 0);
      expect(_overlay, findsNothing);
      expect(Theme.of(t.element(find.byType(AppearanceCard))).brightness,
          Brightness.dark);
      expect(
          _background(t),
          AppConstants.themeFor(auth.accent, Brightness.dark)
              .scaffoldBackgroundColor);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
  }
}
