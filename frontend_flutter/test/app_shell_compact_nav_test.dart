import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  for (final width in [320.0, 390.0, 430.0]) {
    for (final scale in [1.0, 1.8]) {
      testWidgets(
          'equal phone navigation alignment at ${width.toInt()}px, text $scale',
          (tester) async {
        tester.view.physicalSize = Size(width, 800);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final auth = AuthProvider();
        addTearDown(auth.dispose);
        final scaffold = GlobalKey<ScaffoldState>();
        final selected = ValueNotifier<int>(0);
        addTearDown(selected.dispose);
        await tester.pumpWidget(ChangeNotifierProvider.value(
          value: auth,
          child: MaterialApp(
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
                child: const SizedBox.shrink(),
              ),
            ),
          ),
        ));
        await tester.pumpAndSettle();
        final destinations = [
          'Dashboard',
          'Students',
          'Faculty',
          'Classes',
          'Timetable'
        ].map((label) => find.byKey(ValueKey('phone-tab-$label'))).toList();
        for (final destination in destinations) {
          expect(destination, findsOneWidget);
        }
        final pill = find.byKey(const ValueKey('phone-tab-active-pill'));
        expect(pill, findsOneWidget);
        final before = tester.getRect(pill).left;
        selected.value = 2;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        final midpoint = tester.getRect(pill).left;
        await tester.pumpAndSettle();
        final after = tester.getRect(pill).left;
        expect(midpoint, greaterThan(before));
        expect(midpoint, lessThan(after));
        expect(tester.getRect(pill).left,
            closeTo(tester.getRect(destinations[2]).left, 0.1));
        for (final index in [0, 1, 2, 3, 4]) {
          selected.value = index;
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 100));
          expect(tester.takeException(), isNull);
          await tester.pumpAndSettle();
          final first = tester.getRect(destinations[0]);
          final firstIcon = tester.getCenter(find
              .descendant(of: destinations[0], matching: find.byWidgetPredicate((w) => w is Icon))
              .first);
          for (var n = 0; n < 5; n++) {
            final rect = tester.getRect(destinations[n]);
            final icon = tester.getCenter(find
                .descendant(of: destinations[n], matching: find.byWidgetPredicate((w) => w is Icon))
                .first);
            expect(rect.height, closeTo(first.height, 0.01));
            expect(rect.top, closeTo(first.top, 0.01));
            expect(icon.dy, closeTo(firstIcon.dy, 0.01));
            expect(rect.width, greaterThanOrEqualTo(48));
            expect(rect.height, greaterThanOrEqualTo(48));
          }
          final active = [0, 1, 2, 3, 4].indexOf(index);
          final activeIndex = active < 0 ? 4 : active;
          final activeWidth = tester.getRect(destinations[activeIndex]).width;
          for (var n = 0; n < 5; n++) {
            if (n != activeIndex)
              expect(activeWidth,
                  greaterThan(tester.getRect(destinations[n]).width));
          }
          expect(tester.takeException(), isNull);
        }
        // Resize mid-session before animations settle; a previous wide
        // row must not overflow a newly compact viewport.
        tester.view.physicalSize = Size(width == 390 ? 320 : 390, 800);
        await tester.pump();
        expect(tester.takeException(), isNull);
        tester.view.physicalSize = Size(width, 800);
        await tester.pump();
        expect(tester.takeException(), isNull);
        await tester.pumpAndSettle();
        await tester.tap(destinations[2]);
        await tester.pumpAndSettle();
        expect(selected.value, 2);
        await tester.tap(destinations[3]);
        await tester.pumpAndSettle();
        expect(selected.value, 3);
        await tester.tap(destinations[4]);
        await tester.pumpAndSettle();
        expect(selected.value, 4);
        await tester.tap(find.byTooltip("Open navigation menu"));
        await tester.pumpAndSettle();
        expect(scaffold.currentState!.isDrawerOpen, isTrue);
      });
    }
  }
}
