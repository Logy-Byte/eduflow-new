import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:eduflow_app/widgets/dashboard_campus_environment.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    // Widget tests normally use Ahem; load the actual bundled family to
    // verify the upgraded glyph metrics rather than an artificial font.
    final loader = FontLoader(AppConstants.uiFontFamily);
    for (final weight in [400, 500, 600, 700, 800, 900]) {
      loader.addFont(rootBundle.load('assets/fonts/Nunito-$weight.ttf'));
    }
    for (final weight in [400, 700]) {
      loader.addFont(rootBundle.load('assets/fonts/Nunito-Italic-$weight.ttf'));
    }
    await loader.load();
  });

  test('light and dark theme use the local rounded family at real weights',
      () async {
    for (final theme in [AppConstants.lightTheme, AppConstants.darkTheme]) {
      expect(theme.textTheme.bodyMedium?.fontFamily, 'Nunito');
      expect(theme.textTheme.headlineLarge?.fontFamily, 'Nunito');
      expect(theme.textTheme.labelSmall?.fontFamily, 'Nunito');
      expect(theme.primaryTextTheme.bodyMedium?.fontFamily, 'Nunito');
      expect(theme.inputDecorationTheme.labelStyle?.fontFamily, 'Nunito');
      expect(theme.floatingActionButtonTheme.extendedTextStyle?.fontFamily,
          'Nunito');
    }
    expect((await rootBundle.loadString('assets/fonts/OFL.txt')),
        contains('SIL OPEN FONT LICENSE'));
    final painter = TextPainter(
      text: const TextSpan(
          text: 'Attendance',
          style: TextStyle(
            fontFamily: 'Nunito',
            fontSize: 10,
            fontWeight: FontWeight.w700,
          )),
      textDirection: TextDirection.ltr,
    )..layout();
    expect(painter.width, greaterThan(40));
    expect(painter.width, lessThan(63));
    painter.dispose();
  });

  for (final width in [320.0, 390.0]) {
    for (final scale in [1.0, 1.8]) {
      testWidgets(
          'rounded font actual ${width.toInt()}px ${scale}x phone shell and sidebar',
          (tester) async {
        tester.view.physicalSize = Size(width, 820);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final selected = ValueNotifier<int>(0);
        final scaffold = GlobalKey<ScaffoldState>();
        await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
          create: (_) => AuthProvider(),
          child: MaterialApp(
            theme:
                width == 320 ? AppConstants.lightTheme : AppConstants.darkTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: ValueListenableBuilder<int>(
              valueListenable: selected,
              builder: (context, index, _) => AppShell(
                selectedIndex: index,
                onDestinationSelected: (value) => selected.value = value,
                scaffoldKey: scaffold,
                onDrawerChanged: (_) {},
                child: const SizedBox.expand(),
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        expect(find.text('EduFlow'), findsOneWidget);
        final titleElement = tester.element(find.text('EduFlow'));
        expect(DefaultTextStyle.of(titleElement).style.fontFamily, 'Nunito');
        final tabs = [
          'Dashboard',
          'Students',
          'Faculty',
          'Classes',
          'Timetable'
        ];
        for (final tab in tabs) {
          final finder = find.byKey(ValueKey('phone-tab-$tab'));
          expect(tester.getSize(finder).height, greaterThanOrEqualTo(48));
          expect(tester.getSize(finder).width, greaterThanOrEqualTo(48));
        }
        // Route selection and font-aware label fit, then drawer labels.
        await tester.tap(find.byKey(const ValueKey('phone-tab-Timetable')));
        await tester.pumpAndSettle();
        expect(selected.value, 4);
        final activeTab = find.byKey(const ValueKey('phone-tab-Timetable'));
        final text =
            find.descendant(of: activeTab, matching: find.text('Timetable'));
        if (scale == 1.0) expect(text, findsOneWidget);
        if (text.evaluate().isNotEmpty) {
          expect(tester.getRect(text).right,
              lessThanOrEqualTo(tester.getRect(activeTab).right));
        }
        expect(
            tester
                .widget<Semantics>(
                    find.byKey(const ValueKey('phone-tab-semantics-Timetable')))
                .properties
                .label,
            'Timetable');
        await tester.tap(find.byTooltip('Open navigation menu'));
        await tester.pumpAndSettle();
        expect(scaffold.currentState!.isDrawerOpen, isTrue);
        expect(find.text('Logout'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        selected.dispose();
      });
    }
  }
  for (final width in [320.0, 390.0]) {
    testWidgets(
        'actual rounded text welcome screen fits at ${width.toInt()}px 1.8x',
        (tester) async {
      tester.view.physicalSize = Size(width, 820);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: AppConstants.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
              disableAnimations: true,
              textScaler: const TextScaler.linear(1.8)),
          child: child!,
        ),
        home: Scaffold(
            body: SingleChildScrollView(
          child: DashboardCampusEnvironment(
              name: 'Alexandra Martinez',
              role: 'Your Campus Dashboard',
              now: DateTime(2026, 12, 23, 14)),
        )),
      ));
      await tester.pumpAndSettle();
      final hero = tester.getRect(find.byType(DashboardCampusEnvironment));
      for (final text in [
        'Good afternoon',
        'Alexandra Martinez',
        'Welcome to EduFlow',
        'Your Campus Dashboard'
      ]) {
        final rect = tester.getRect(find.text(text));
        expect(rect.left, greaterThanOrEqualTo(hero.left));
        expect(rect.right, lessThanOrEqualTo(hero.right));
        expect(rect.bottom, lessThanOrEqualTo(hero.bottom));
      }
      expect(tester.takeException(), isNull);
    });
  }
}
