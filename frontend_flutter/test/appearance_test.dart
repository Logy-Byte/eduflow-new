import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/appearance_card.dart';
import 'package:eduflow_app/widgets/eduflow_logo.dart';
import 'package:eduflow_app/widgets/eduflow_spring_switch.dart';

Widget _app(AuthProvider auth, {bool reducedMotion = false}) =>
    ChangeNotifierProvider<AuthProvider>.value(
      value: auth,
      child: Consumer<AuthProvider>(
        builder: (_, a, __) => MaterialApp(
          theme: AppConstants.themeFor(a.accent, Brightness.light),
          darkTheme: AppConstants.themeFor(a.accent, Brightness.dark),
          themeMode: a.isDarkMode ? ThemeMode.dark : ThemeMode.light,
          themeAnimationDuration: Duration.zero,
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(1.3),
                disableAnimations: reducedMotion,
              ),
              child: child!),
          home: const Scaffold(
              body: SingleChildScrollView(child: AppearanceCard())),
        ),
      ),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
      'choosing an accent updates provider before preferences IO and theme',
      (tester) async {
    final auth = AuthProvider();
    await tester.pumpWidget(_app(auth));
    final target = AppConstants.accentChoices[2];
    await tester.tap(find.byKey(ValueKey('accent-${target.toARGB32()}')));
    expect(auth.accent.toARGB32(), target.toARGB32());
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('eduflow_accent'), target.toARGB32());
    final ctx = tester.element(find.byType(AppearanceCard));
    expect(
        Theme.of(ctx).colorScheme.primary, isNot(AppConstants.primaryIndigo));
  });

  test('any opaque custom accent persists and rapid choices retain last value',
      () async {
    final auth = AuthProvider();
    var notifications = 0;
    auth.addListener(() => notifications++);
    final first = auth.setAccent(const Color(0xff123456));
    final last = auth.setAccent(const Color(0xfff5e8a0));
    expect(auth.accent, const Color(0xfff5e8a0));
    expect(notifications, 2);
    await Future.wait([first, last]);
    final reloaded = AuthProvider();
    await reloaded.init();
    expect(reloaded.accent, const Color(0xfff5e8a0));
    await auth.setAccent(const Color(0x00123456));
    expect(auth.accent, const Color(0xfff5e8a0));
  });

  test('hex parser accepts short and full RGB, rejects malformed or alpha', () {
    expect(AppConstants.parseAccentHex(' #aBc '), const Color(0xffaabbcc));
    expect(AppConstants.parseAccentHex('123456'), const Color(0xff123456));
    for (final input in ['', '#zzzzzz', '#1234', '00123456', '##ABC']) {
      expect(AppConstants.parseAccentHex(input), isNull);
    }
  });

  test('custom extremes have accessible readable accent tokens in both themes',
      () {
    for (final brightness in Brightness.values) {
      for (final color in const [
        Colors.white,
        Colors.black,
        Color(0xffffff00),
        Color(0xff125235)
      ]) {
        final theme = AppConstants.themeFor(color, brightness);
        expect(
            identical(theme, AppConstants.themeFor(color, brightness)), isTrue);
        final cs = theme.colorScheme;
        expect(AppConstants.contrastRatio(cs.primary, cs.onPrimary),
            greaterThanOrEqualTo(4.5));
        expect(
            AppConstants.contrastRatio(cs.primary, cs.surfaceContainerHighest),
            greaterThanOrEqualTo(4.5));
        expect(
            AppConstants.contrastRatio(
                cs.primaryContainer, cs.onPrimaryContainer),
            greaterThanOrEqualTo(4.5));
      }
    }
  });

  testWidgets('the motion-aware dark switch toggles provider immediately',
      (tester) async {
    final auth = AuthProvider();
    await tester.pumpWidget(_app(auth, reducedMotion: true));
    final toggle = find.byKey(const ValueKey('appearance-dark-toggle'));
    expect(find.byType(EduFlowSpringSwitchTile), findsOneWidget);
    await tester.tap(toggle);
    expect(auth.isDarkMode, isTrue);
    await tester.pump();
    expect(tester.widget<EduFlowSpringSwitchTile>(toggle).value, isTrue);
    await tester.tap(toggle);
    expect(auth.isDarkMode, isFalse);
    await tester.pumpAndSettle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('eduflow_dark_mode'), isFalse);
  });

  for (final width in [320.0, 430.0, 1200.0]) {
    for (final dark in [false, true]) {
      testWidgets('custom picker $width dark=$dark', (tester) async {
        tester.view.physicalSize = Size(width, 820);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final auth = AuthProvider();
        if (dark) auth.toggleDarkMode();
        await tester.pumpWidget(_app(auth));
        await tester.pumpAndSettle();
        final other = find.byKey(const ValueKey('accent-other'));
        await tester.ensureVisible(other);
        await tester.tap(other);
        await tester.pumpAndSettle();
        expect(find.text('Custom accent'), findsOneWidget);
        final hex = find.byKey(const ValueKey('custom-accent-hex'));
        final apply = find.byKey(const ValueKey('custom-accent-apply'));
        await tester.ensureVisible(hex);
        await tester.enterText(hex, '#XYZ123');
        await tester.pumpAndSettle();
        expect(tester.widget<FilledButton>(apply).onPressed, isNull);
        await tester.enterText(hex, '#123456');
        await tester.pumpAndSettle();
        expect(tester.widget<FilledButton>(apply).onPressed, isNotNull);
        expect(auth.accent, AppConstants.primaryIndigo);
        expect(find.text('#123456'), findsWidgets);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(apply);
        await tester.tap(apply);
        await tester.pumpAndSettle();
        expect(auth.accent, const Color(0xff123456));
        expect(find.text('Selected: #123456'), findsOneWidget);
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getInt('eduflow_accent'), 0xff123456);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('color sliders preview locally and cancel preserves accent',
      (tester) async {
    final auth = AuthProvider();
    await tester.pumpWidget(_app(auth));
    await tester.ensureVisible(find.byKey(const ValueKey('accent-other')));
    await tester.tap(find.byKey(const ValueKey('accent-other')));
    await tester.pumpAndSettle();
    final slider = find.byType(Slider).first;
    await tester.ensureVisible(slider);
    final center = tester.getCenter(slider);
    await tester.tapAt(center);
    await tester.pumpAndSettle();
    final input = tester
        .widget<TextField>(find.byKey(const ValueKey('custom-accent-hex')));
    expect(input.controller!.text, isNot(AppConstants.accentHex(auth.accent)));
    expect(auth.accent, AppConstants.primaryIndigo);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(auth.accent, AppConstants.primaryIndigo);
  });

  testWidgets('logo renders at a given size', (tester) async {
    await tester.pumpWidget(
        const MaterialApp(home: Center(child: EduFlowLogo(size: 60))));
    expect(tester.getSize(find.byType(EduFlowLogo)), const Size(60, 60));
  });
}
