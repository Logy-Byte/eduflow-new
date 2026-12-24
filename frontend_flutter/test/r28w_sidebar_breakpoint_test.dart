import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _Owner extends AuthProvider {
  @override
  bool get isAuthenticated => true;
  @override
  bool hasPermission(String name) => true;
}

void main() {
  for (final dark in [false, true]) {
    testWidgets('Home and module navigation across 899/900px dark=$dark',
        (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(899, 850);
      addTearDown(t.view.reset);
      final scaffold = GlobalKey<ScaffoldState>();
      var selected = 0;
      await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
        create: (_) => _Owner(),
        child: MaterialApp(
          theme: dark ? ThemeData.dark() : ThemeData.light(),
          home: StatefulBuilder(
            builder: (_, set) => AppShell(
              scaffoldKey: scaffold,
              selectedIndex: selected,
              onDrawerChanged: (_) {},
              onDestinationSelected: (i) => set(() => selected = i),
              child: Center(child: Text('Destination $selected')),
            ),
          ),
        ),
      ));
      await t.pumpAndSettle();
      final menu = find.byTooltip('Open navigation menu');
      final rail = find.byKey(const ValueKey('desktop-content'));
      expect(menu, findsOneWidget);
      expect(rail, findsNothing);
      t.view.physicalSize = const Size(900, 850);
      await t.pumpAndSettle();
      expect(menu, findsNothing);
      expect(rail, findsOneWidget);
      expect(find.text('Destination 0'), findsOneWidget);
      final expanded = t.getRect(rail);
      await t.tap(find.byTooltip('Collapse sidebar'));
      await t.pumpAndSettle();
      expect(menu, findsNothing);
      final collapsed = t.getRect(rail);
      expect(collapsed.width, greaterThan(expanded.width));
      expect(collapsed.right, closeTo(900, 1));
      await t.tap(find.byKey(const ValueKey('sidebar-destination-1')));
      await t.pumpAndSettle();
      expect(find.text('Destination 1'), findsOneWidget);
      expect(menu, findsNothing);
      t.view.physicalSize = const Size(899, 850);
      await t.pumpAndSettle();
      expect(menu, findsOneWidget);
      expect(rail, findsNothing);
      expect(find.text('Destination 1'), findsOneWidget);
      await t.tap(menu);
      await t.pumpAndSettle();
      expect(scaffold.currentState!.isDrawerOpen, isTrue);
      await t.tapAt(const Offset(895, 425));
      await t.pumpAndSettle();
      t.view.physicalSize = const Size(900, 850);
      await t.pumpAndSettle();
      expect(menu, findsNothing);
      expect(rail, findsOneWidget);
      expect(find.text('Destination 1'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
