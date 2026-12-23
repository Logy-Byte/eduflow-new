import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';

class _Auth extends AuthProvider {
  @override
  bool hasPermission(String _) => true;
  @override
  bool get isAuthenticated => true;
}

void main() {
  for (final width in [320.0, 390.0, 430.0]) {
    testWidgets(
        'drawer opens with selected platform destination in viewport $width',
        (t) async {
      t.view.physicalSize = Size(width, 740);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final key = GlobalKey<ScaffoldState>();
      var index = 15;
      await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
          create: (_) => _Auth(),
          child: MaterialApp(
              home: StatefulBuilder(
                  builder: (context, set) => AppShell(
                      selectedIndex: index,
                      onDestinationSelected: (i) {
                        key.currentState?.closeDrawer();
                        set(() => index = i);
                      },
                      scaffoldKey: key,
                      onDrawerChanged: (_) {},
                      child: const SizedBox.expand())))));
      await t.pumpAndSettle();
      for (var n = 0; n < 2; n++) {
        await t.tap(find.byTooltip('Open navigation menu'));
        await t.pumpAndSettle();
        final selected = find.byKey(const ValueKey('sidebar-destination-15'));
        expect(selected, findsOneWidget);
        final row = t.getRect(selected);
        expect(row.top, greaterThanOrEqualTo(0));
        expect(row.bottom, lessThanOrEqualTo(740));
        final scrollable = find
            .descendant(
                of: find.byType(Drawer), matching: find.byType(Scrollable))
            .first;
        final screen = t.getRect(scrollable);
        expect(row.top, greaterThanOrEqualTo(screen.top));
        expect(row.bottom, lessThanOrEqualTo(screen.bottom));
        expect(
            find.byKey(const ValueKey('sidebar-destination-15')).hitTestable(),
            findsOneWidget);
        key.currentState!.closeDrawer();
        await t.pumpAndSettle();
      }
      expect(t.takeException(), isNull);
    });
  }
}
