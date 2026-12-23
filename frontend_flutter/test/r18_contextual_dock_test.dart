import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets(
        'sidebar destinations become active fifth slots and restore defaults at $width',
        (t) async {
      t.view.physicalSize = Size(width, 840);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final selected = ValueNotifier(0);
      addTearDown(selected.dispose);
      final scaffold = GlobalKey<ScaffoldState>();
      await t.pumpWidget(ChangeNotifierProvider(
          create: (_) => AuthProvider(),
          child: MaterialApp(
              theme: AppConstants.lightTheme,
              home: ValueListenableBuilder(
                  valueListenable: selected,
                  builder: (c, int i, _) => AppShell(
                      selectedIndex: i,
                      onDestinationSelected: (x) => selected.value = x,
                      scaffoldKey: scaffold,
                      onDrawerChanged: (_) {},
                      child: const SizedBox.expand())))));
      await t.pumpAndSettle();
      for (final route in [13, 15, 12, 5, 20]) {
        selected.value = route;
        await t.pump();
        await t.pumpAndSettle();
        final label = AppShell.destinations[route].title;
        final dest = find.byKey(ValueKey('phone-tab-$label'));
        expect(dest, findsOneWidget);
        final semantics = t
            .widget<Semantics>(
                find.byKey(ValueKey('phone-tab-semantics-$label')))
            .properties;
        expect(semantics.selected, isTrue);
        expect(semantics.label, label);
        expect(
            t.getRect(dest).left,
            greaterThan(t
                .getRect(find.byKey(const ValueKey('phone-tab-Classes')))
                .left));
        expect(find.byKey(const ValueKey('phone-tab-Timetable')), findsNothing);
        expect(find.descendant(of: dest, matching: find.byType(Text)),
            findsOneWidget);
        await t.tap(find.byKey(const ValueKey('phone-tab-Dashboard')));
        await t.pumpAndSettle();
        expect(selected.value, 0);
        expect(
            find.byKey(const ValueKey('phone-tab-Timetable')), findsOneWidget);
      }
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    });
  }
}
