import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/widgets/dashboard_campus_environment.dart';
import 'package:eduflow_app/widgets/dashboard_reference_scene.dart';

void main() {
  for (final width in [320.0, 390.0, 768.0, 1280.0]) {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      for (final entry in [
        (8, 'Good morning'),
        (14, 'Good afternoon'),
        (18, 'Good evening'),
        (22, 'Good evening')
      ]) {
        testWidgets('campus $width ${brightness.name} ${entry.$1} ${entry.$2}',
            (tester) async {
          await tester.binding.setSurfaceSize(Size(width, 640));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          await tester.pumpWidget(MaterialApp(
              theme: ThemeData(brightness: brightness),
              home: MediaQuery(
                  data: MediaQueryData(
                      size: Size(width, 640),
                      disableAnimations: true,
                      textScaler: const TextScaler.linear(1)),
                  child: Scaffold(
                      body: SingleChildScrollView(
                          child: DashboardCampusEnvironment(
                              name: 'Alexandra Martinez',
                              role: 'Administrator',
                              now: DateTime(2026, 12, 23, entry.$1)))))));
          await tester.pumpAndSettle();
          expect(find.text(entry.$2), findsOneWidget);
          expect(find.text('Alexandra Martinez'), findsOneWidget);
          expect(find.text('Administrator'), findsOneWidget);
          expect(find.text('North Campus'), findsNothing);
          expect(find.text('Welcome to EduFlow'), findsOneWidget);
          expect(find.byKey(const ValueKey('campus-school-layer')),
              findsOneWidget);
          expect(find.byKey(const ValueKey('campus-terrain-layer')),
              findsOneWidget);
          expect(find.byType(DashboardReferenceScene), findsOneWidget);
          if (width == 1280) {
            expect(find.byKey(const ValueKey('campus-wide-edge-blend')),
                findsOneWidget);
          }
          expect(tester.takeException(), isNull);
          final hero = tester.getRect(find.byType(DashboardCampusEnvironment));
          final art = tester.getRect(find.byType(DashboardReferenceScene));
          expect(
              hero.height,
              greaterThanOrEqualTo(width < 360
                  ? 350
                  : width < 480
                      ? 380
                      : 395));
          expect(hero.height, lessThan(width < 480 ? 590 : 650));
          expect(art.size, hero.size);
          expect(hero.contains(art.topLeft), true);
          expect(art.right, lessThanOrEqualTo(hero.right));
          expect(art.bottom, lessThanOrEqualTo(hero.bottom));
          await tester.pumpWidget(const SizedBox());
        });
      }
    }
  }
  for (final width in [320.0, 390.0, 768.0, 1280.0]) {
    testWidgets('large text welcome hero grows without clipping at $width',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
              size: Size(width, 800),
              textScaler: const TextScaler.linear(1.6),
              disableAnimations: true),
          child: Scaffold(
              body: SingleChildScrollView(
            child: DashboardCampusEnvironment(
                name: 'Alexandra Martinez',
                role: 'Your Campus Dashboard',
                now: DateTime(2026, 12, 23, 14)),
          )),
        ),
      ));
      await tester.pumpAndSettle();
      final rect = tester.getRect(find.byType(DashboardCampusEnvironment));
      for (final text in [
        'Good afternoon',
        'Alexandra Martinez',
        'Welcome to EduFlow',
        'Your Campus Dashboard'
      ]) {
        final textRect = tester.getRect(find.text(text));
        expect(textRect.left, greaterThanOrEqualTo(rect.left));
        expect(textRect.right, lessThanOrEqualTo(rect.right));
        expect(textRect.bottom, lessThanOrEqualTo(rect.bottom));
      }
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('animated paint stops offscreen, ticker disabled and disposal',
      (tester) async {
    final scroll = ScrollController();
    await tester.binding.setSurfaceSize(const Size(390, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Widget page(bool enabled) => MaterialApp(
        home: TickerMode(
            enabled: enabled,
            child: Scaffold(
                body: SingleChildScrollView(
                    controller: scroll,
                    child: Column(children: [
                      DashboardCampusEnvironment(
                          name: 'Principal',
                          role: 'School',
                          now: DateTime(2026, 12, 23, 8)),
                      const SizedBox(height: 1200)
                    ])))));
    await tester.pumpWidget(page(true));
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.binding.hasScheduledFrame, true);
    scroll.jumpTo(700);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.binding.hasScheduledFrame, false);
    scroll.jumpTo(0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.binding.hasScheduledFrame, true);
    await tester.pumpWidget(page(false));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.binding.hasScheduledFrame, false);
    await tester.pumpWidget(const SizedBox());
    scroll.dispose();
    expect(tester.takeException(), isNull);
  });
  testWidgets(
      'edge-to-edge scene has real bounded scroll-depth and stationary text',
      (tester) async {
    final offset = ValueNotifier<double>(0);
    await tester.binding.setSurfaceSize(const Size(390, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Widget page(bool reduced) => MaterialApp(
        home: MediaQuery(
            data: MediaQueryData(
                size: const Size(390, 640), disableAnimations: reduced),
            child: Scaffold(
                body: SingleChildScrollView(
                    child: DashboardCampusEnvironment(
                        name: 'Principal',
                        role: 'Campus dashboard',
                        now: DateTime(2026, 12, 23, 14),
                        scrollOffset: offset)))));
    await tester.pumpWidget(page(false));
    await tester.pumpAndSettle();
    final scene = find.byType(DashboardCampusEnvironment);
    final art = find.byType(DashboardReferenceScene);
    final name = find.text('Principal');
    expect(tester.getSize(scene).width, 390);
    expect(tester.getTopLeft(scene).dx, 0);
    expect(find.descendant(of: scene, matching: find.byType(ClipRRect)),
        findsNothing);
    final start = tester.getTopLeft(art);
    final textStart = tester.getTopLeft(name);
    final painter = tester
        .widget<CustomPaint>(
            find.byKey(const ValueKey('campus-motion-overlay')))
        .painter!;
    var repaints = 0;
    void repaint() => repaints++;
    painter.addListener(repaint);
    offset.value = 80;
    await tester.pump();
    expect(repaints, greaterThan(0));
    expect(tester.getTopLeft(art), start);
    expect(tester.getTopLeft(name), textStart);
    offset.value = 800;
    await tester.pump();
    expect(tester.getTopLeft(art), start);
    expect(tester.getRect(art).bottom,
        lessThanOrEqualTo(tester.getRect(scene).bottom));
    painter.removeListener(repaint);
    await tester.pumpWidget(page(true));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(art), start);
    offset.value = 100;
    await tester.pump();
    expect(tester.getTopLeft(art), start);
    await tester.pumpWidget(const SizedBox());
    offset.dispose();
    expect(tester.takeException(), isNull);
  });

  testWidgets('welcome hero contains only the requested text and full scene',
      (t) async {
    await t.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(MaterialApp(
      home: MediaQuery(
        data:
            const MediaQueryData(size: Size(320, 700), disableAnimations: true),
        child: Scaffold(
            body: SingleChildScrollView(
          child: DashboardCampusEnvironment(
            name: 'Alex Morgan',
            role: 'Your Campus Dashboard',
            now: DateTime(2026, 12, 23, 14),
          ),
        )),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('Good afternoon'), findsOneWidget);
    expect(find.text('Alex Morgan'), findsOneWidget);
    expect(find.text('Welcome to EduFlow'), findsOneWidget);
    expect(find.text('Your Campus Dashboard'), findsOneWidget);
    for (final label in [
      'Principal',
      'Main Campus',
      'Students',
      'Attendance',
      'Classes Today',
      'Explore Dashboard'
    ]) {
      expect(find.text(label), findsNothing);
    }
    expect(find.byTooltip('Switch campus'), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
    expect(find.byKey(const ValueKey('campus-school-layer')), findsOneWidget);
    expect(find.byKey(const ValueKey('campus-terrain-layer')), findsOneWidget);
    expect(t.getSize(find.byType(DashboardReferenceScene)),
        t.getSize(find.byType(DashboardCampusEnvironment)));
    expect(t.takeException(), isNull);
  });

  testWidgets('phase boundaries use local clock at 06/12/17/20',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final entry in [
      (5, 'Good evening'),
      (6, 'Good morning'),
      (12, 'Good afternoon'),
      (17, 'Good evening'),
      (20, 'Good evening')
    ]) {
      await tester.pumpWidget(MaterialApp(
          home: MediaQuery(
        data:
            const MediaQueryData(size: Size(390, 720), disableAnimations: true),
        child: Scaffold(
            body: DashboardCampusEnvironment(
                name: 'Alex Morgan',
                role: 'Your Campus Dashboard',
                now: DateTime(2026, 12, 23, entry.$1))),
      )));
      await tester.pumpAndSettle();
      expect(find.text(entry.$2), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('campus weather pauses underneath a non-opaque dialog',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 720));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(
        theme: ThemeData(splashFactory: InkRipple.splashFactory),
        home: Scaffold(
            body: Builder(
          builder: (context) => Column(children: [
            DashboardCampusEnvironment(
              name: 'Alex Morgan',
              role: 'Your Campus Dashboard',
              now: DateTime(2026, 12, 23, 14),
            ),
            TextButton(
                onPressed: () => showDialog<void>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        content: const Text('Open details'),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(ctx),
                              child: const Text('Close details'))
                        ],
                      ),
                    ),
                child: const Text('Details')),
          ]),
        ))));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 250));
    final scene = find.byType(DashboardReferenceScene);
    final motion = tester.widget<DashboardReferenceScene>(scene).motion;
    expect(motion.value, greaterThan(0));
    await tester.tap(find.text('Details'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final paused = motion.value;
    await tester.pump(const Duration(milliseconds: 700));
    expect(motion.value, paused);
    await tester.tap(find.text('Close details'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    await tester.pump(const Duration(milliseconds: 250));
    expect(motion.value, greaterThan(paused));
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
