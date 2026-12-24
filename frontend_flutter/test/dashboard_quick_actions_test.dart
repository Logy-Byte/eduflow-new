import 'dart:ui' show PointerDeviceKind, ImageFilter;
import 'package:eduflow_app/widgets/dashboard_quick_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final size in [
    const Size(320, 820),
    const Size(390, 730),
    const Size(320, 650),
    const Size(430, 820),
    const Size(1024, 820)
  ]) {
    testWidgets(
        '$size all nine fan action targets with no decorative connectors or collisions',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const labels = [
        'Add Student',
        'Class Attendance',
        'Fee Estimates',
        'Exam',
        'Timetable',
        'Notice Board',
        'Staff Ops',
        'Student Services',
        'Platform Admin'
      ];
      int? selected;
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
        bottomNavigationBar: const SizedBox(height: 56),
        floatingActionButton: DashboardQuickActions(
            actions: List.generate(
                labels.length,
                (i) => DashboardAction(
                    label: labels[i],
                    icon: Icons.school_outlined,
                    onTap: () => selected = i))),
      )));
      await tester
          .tap(find.byKey(const ValueKey('dashboard-quick-actions-open')));
      await tester.pumpAndSettle();
      expect(
          find.byWidgetPredicate((w) =>
              w is CustomPaint &&
              w.painter?.runtimeType.toString() == '_FanArcPainter'),
          findsNothing);
      final fab = tester
          .getRect(find.byKey(const ValueKey('dashboard-quick-actions-close')));
      final rects = <Rect>[];
      final centers = <Offset>[];
      for (final label in labels) {
        final cell = find.byKey(ValueKey('dashboard-fan-cell-$label'));
        expect(cell, findsOneWidget,
            reason: 'Every action must be on an arc, not off-screen or paged');
        final action = find.byKey(ValueKey('dashboard-action-$label'));
        final tile = tester.getRect(cell);
        final icon = tester.getRect(find.descendant(
            of: action, matching: find.byIcon(Icons.school_outlined)));
        centers.add(icon.center - fab.center);
        expect(icon.center.dx, lessThanOrEqualTo(fab.center.dx + .1));
        expect(icon.center.dy, lessThan(fab.center.dy));
        expect(tester.getRect(find.text(label)).top, greaterThan(icon.bottom));
        expect(tile.left, greaterThanOrEqualTo(0));
        expect(tile.right, lessThanOrEqualTo(size.width));
        expect(tile.top, greaterThanOrEqualTo(0));
        expect(tile.bottom, lessThanOrEqualTo(fab.bottom));
        expect(tile.overlaps(fab), isFalse);
        expect(rects.any((r) => r.overlaps(tile)), isFalse);
        rects.add(tile);
      }
      // Each group follows the same ellipse (circles are the special case x=y).
      final bandAxes = <Offset>[];
      for (final group in [
        centers.sublist(0, 2),
        centers.sublist(2, 5),
        centers.sublist(5, 9)
      ]) {
        final a = group.first, b = group.last;
        final x1 = a.dx * a.dx,
            y1 = a.dy * a.dy,
            x2 = b.dx * b.dx,
            y2 = b.dy * b.dy;
        final det = x1 * y2 - x2 * y1;
        final u = (y2 - y1) / det, v = (x1 - x2) / det;
        expect(u, greaterThan(0));
        expect(v, greaterThan(0));
        for (final p in group) {
          expect(p.dx * p.dx * u + p.dy * p.dy * v, closeTo(1, .015));
        }
        bandAxes.add(Offset(1 / u, 1 / v));
      }
      expect(bandAxes[0].dx, lessThan(bandAxes[1].dx));
      expect(bandAxes[1].dx, lessThan(bandAxes[2].dx));
      expect(find.byKey(const ValueKey('dashboard-quick-actions-next')),
          findsNothing);
      expect(find.byKey(const ValueKey('dashboard-quick-actions-prev')),
          findsNothing);
      await tester.tap(find.text(labels.last));
      await tester.pumpAndSettle();
      expect(selected, 8);
      expect(find.text(labels.first), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  for (final width in [320.0, 430.0, 1024.0]) {
    for (final reduced in [false, true]) {
      testWidgets('Quick actions $width reduced=$reduced', (tester) async {
        tester.view.physicalSize = Size(width, 820);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        int? selected;
        await tester.pumpWidget(MaterialApp(
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
              child: child!),
          home: Scaffold(
            body: const Center(child: Text('Existing dashboard')),
            bottomNavigationBar: const SizedBox(
                height: 56, child: Center(child: Text('Bottom navigation'))),
            floatingActionButton: DashboardQuickActions(
                actions: List.generate(
                    9,
                    (i) => DashboardAction(
                        label: 'Action ${i + 1}',
                        icon: Icons.school_outlined,
                        onTap: () => selected = i))),
          ),
        ));
        final open = find.byKey(const ValueKey('dashboard-quick-actions-open'));
        await tester.tap(open);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byKey(const ValueKey('dashboard-quick-actions-close')),
            findsOneWidget);
        expect(find.text('Action 1'), findsOneWidget);
        await tester.tapAt(const Offset(10, 10));
        await tester.pumpAndSettle();
        expect(find.text('Action 1'), findsNothing);
        expect(selected, isNull);
        await tester.tap(open);
        await tester.pumpAndSettle();
        final last = find.text('Action 9');
        expect(last, findsOneWidget);
        await tester.ensureVisible(last);
        await tester.tap(last);
        await tester.pumpAndSettle();
        expect(selected, 8);
        expect(last, findsNothing);
        await tester.tap(open);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.text('Action 1'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }
  }
  testWidgets(
      'visible action labels have no hover tooltip but retain accessible tap',
      (tester) async {
    tester.view.physicalSize = const Size(390, 730);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();

    const labels = [
      'Add Student',
      'Class Attendance',
      'Fee Estimates',
      'Exam',
      'Timetable',
      'Notice Board',
      'Staff Ops',
      'Student Services',
      'Platform Admin'
    ];
    String? selection;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            bottomNavigationBar: const SizedBox(height: 56),
            floatingActionButton: DashboardQuickActions(actions: [
              for (final label in labels)
                DashboardAction(
                    label: label,
                    icon: Icons.school_outlined,
                    onTap: () => selection = label)
            ]))));
    expect(find.byTooltip('Quick actions'), findsOneWidget);
    await tester
        .tap(find.byKey(const ValueKey('dashboard-quick-actions-open')));
    await tester.pumpAndSettle();
    for (final label in labels) {
      expect(find.text(label), findsOneWidget);
      expect(find.byTooltip(label), findsNothing);
      expect(find.bySemanticsLabel(label), findsOneWidget);
    }
    expect(find.byTooltip('Close quick actions'), findsNothing);
    expect(find.bySemanticsLabel('Close quick actions'), findsOneWidget);
    final action = find.byKey(const ValueKey('dashboard-action-Add Student'));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(tester.getCenter(action));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Add Student'), findsOneWidget,
        reason: 'No duplicate tooltip text after hover');
    await mouse.removePointer();
    await tester.tap(action);
    await tester.pumpAndSettle();
    expect(selection, 'Add Student');
    expect(find.text('Add Student'), findsNothing);
    semantics.dispose();
  });
  testWidgets(
      'mouse stays on base after opening: neither tooltip covers Class Attendance',
      (tester) async {
    tester.view.physicalSize = const Size(390, 730);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    const labels = [
      'Add Student',
      'Class Attendance',
      'Fee Estimates',
      'Exam',
      'Timetable',
      'Notice Board',
      'Staff Ops',
      'Student Services',
      'Platform Admin'
    ];
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            bottomNavigationBar: const SizedBox(height: 56),
            floatingActionButton: DashboardQuickActions(actions: [
              for (final label in labels)
                DashboardAction(
                    label: label, icon: Icons.school_outlined, onTap: () {})
            ]))));
    final open = find.byKey(const ValueKey('dashboard-quick-actions-open'));
    final base = tester.getCenter(open);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    await mouse.moveTo(base);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Quick actions'), findsOneWidget,
        reason: 'Closed base tooltip remains useful');
    await mouse.down(base);
    await mouse.up();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    final close = find.byKey(const ValueKey('dashboard-quick-actions-close'));
    expect(close, findsOneWidget);
    expect(find.byTooltip('Close quick actions'), findsNothing);
    expect(find.text('Close quick actions'), findsNothing);
    expect(find.text('Quick actions'), findsNothing);
    expect(find.text('Class Attendance'), findsOneWidget);
    expect(find.bySemanticsLabel('Close quick actions'), findsOneWidget);
    await mouse.down(base);
    await mouse.up();
    await tester.pumpAndSettle();
    expect(close, findsNothing);
    expect(open, findsOneWidget);
    await mouse.removePointer();
    await tester.tap(open);
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(close, findsNothing);
    semantics.dispose();
    expect(tester.takeException(), isNull);
  });
  for (final reduced in [false, true]) {
    testWidgets(
        'single real backdrop blur, no grey tint, reverse and dismiss reduced=$reduced',
        (tester) async {
      tester.view.physicalSize = const Size(390, 730);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final semantics = tester.ensureSemantics();
      await tester.pumpWidget(MaterialApp(
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
              child: child!),
          home: Scaffold(
              body: const Text('Campus contents'),
              bottomNavigationBar: const SizedBox(height: 56),
              floatingActionButton: DashboardQuickActions(actions: [
                for (var i = 0; i < 9; i++)
                  DashboardAction(
                      label: 'Action ${i + 1}',
                      icon: Icons.school_outlined,
                      onTap: () {})
              ]))));
      final open = find.byKey(const ValueKey('dashboard-quick-actions-open'));
      final blur = find.byType(BackdropFilter);
      final full = ImageFilter.blur(sigmaX: 7, sigmaY: 7).toString();
      final zero = ImageFilter.blur(sigmaX: 0, sigmaY: 0).toString();
      await tester.tap(open);
      await tester.pump();
      expect(blur, findsOneWidget);
      if (!reduced) {
        await tester.pump(const Duration(milliseconds: 100));
        final middle = tester.widget<BackdropFilter>(blur);
        expect(middle.enabled, true);
        expect(middle.filter.toString(), isNot(zero));
        expect(middle.filter.toString(), isNot(full));
      }
      await tester.pumpAndSettle();
      expect(tester.widget<BackdropFilter>(blur).filter.toString(), full);
      expect(tester.widget<BackdropFilter>(blur).enabled, true);
      final barrier = find.byWidgetPredicate((widget) =>
          widget is ModalBarrier &&
          widget.semanticsLabel == 'Dismiss quick actions');
      expect(barrier, findsOneWidget);
      expect(tester.widget<ModalBarrier>(barrier).color, isNull);
      expect(tester.widget<ModalBarrier>(barrier).dismissible, true);
      expect(find.ancestor(of: blur, matching: find.byType(ClipRect)),
          findsWidgets);
      expect(find.descendant(of: blur, matching: find.text('Action 1')),
          findsNothing,
          reason: 'Foreground labels must not be blurred');
      for (var i = 1; i <= 9; i++)
        expect(find.text('Action $i'), findsOneWidget);
      await tester.tapAt(const Offset(10, 10));
      await tester.pump();
      if (!reduced) {
        await tester.pump(const Duration(milliseconds: 70));
        expect(blur, findsOneWidget);
        expect(
            tester.widget<BackdropFilter>(blur).filter.toString(), isNot(full));
      }
      await tester.pumpAndSettle();
      expect(blur, findsNothing);
      expect(find.text('Action 1'), findsNothing);
      await tester.tap(open);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(blur, findsNothing);
      semantics.dispose();
      expect(tester.takeException(), isNull);
    });
  }
}
