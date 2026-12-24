import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Owner extends AuthProvider {
  @override
  bool get isAuthenticated => true;
  @override
  bool hasPermission(String _) => true;
}

void main() {
  for (final width in [320.0, 390.0, 1200.0]) {
    for (final dark in [false, true]) {
      testWidgets('full sidebar order and last settings $width dark=$dark',
          (t) async {
        t.view.physicalSize = Size(width, 850);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final auth = _Owner();
        final taps = <int>[];
        await t.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: MaterialApp(
            theme: dark
                ? ThemeData.dark(useMaterial3: true)
                : ThemeData.light(useMaterial3: true),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(1.3)),
              child: child!,
            ),
            home: AppShell(
              selectedIndex: 0,
              scaffoldKey: GlobalKey<ScaffoldState>(),
              onDrawerChanged: (_) {},
              onDestinationSelected: taps.add,
              child: const SizedBox.shrink(),
            ),
          ),
        ));
        await t.pumpAndSettle();
        if (width < 900) {
          await t.tap(find.byTooltip('Open navigation menu'));
          await t.pumpAndSettle();
        } else {
          expect(find.byTooltip('Collapse sidebar'), findsOneWidget);
        }
        double previous = -double.infinity;
        for (final index in AppShell.sidebarOrder) {
          final item = find.byKey(ValueKey('sidebar-destination-$index'));
          expect(item, findsOneWidget);
          final y = t.getTopLeft(item).dy;
          expect(y, greaterThan(previous),
              reason: AppShell.destinations[index].title);
          previous = y;
        }
        expect(find.byTooltip('Institution settings'), findsNothing);
        expect(
            find.byKey(const ValueKey('sidebar-destination-34')), findsNothing);
        expect(
            find.byKey(const ValueKey('sidebar-destination-35')), findsNothing);
        final settings = find.byKey(const ValueKey('sidebar-destination-12'));
        await t.ensureVisible(settings);
        await t.pumpAndSettle();
        await t.tap(settings);
        await t.pumpAndSettle();
        expect(taps, [12]);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox.shrink());
        auth.dispose();
      });
    }
  }
}
