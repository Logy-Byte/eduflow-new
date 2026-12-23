import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/screens/dashboard_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';

class _Owner extends AuthProvider {
  @override
  bool get isAuthenticated => true;
  @override
  bool hasPermission(String p) => true;
  @override
  UserProfile? get user => UserProfile(
      id: 1,
      email: 'preview@example.invalid',
      fullName: 'Sample Owner',
      userType: 'staff',
      roleKey: 'owner',
      roleName: 'Owner',
      permissions: []);
}

void main() {
  for (final width in [320.0, 390.0, 1200.0]) {
    testWidgets('Dashboard Add Student goes directly to shared form at $width',
        (t) async {
      t.view.physicalSize = Size(width, 840);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final nav = <int>[];
      final classes = Completer<http.Response>();
      await http.runWithClient(() async {
        await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
            create: (_) => _Owner(),
            child: MaterialApp(
                builder: (c, w) => MediaQuery(
                    data: MediaQuery.of(c).copyWith(disableAnimations: true),
                    child: w!),
                home: DashboardScreen(onNavigate: nav.add))));
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('Quick actions'));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('dashboard-action-Add Student')));
        await t.pump();
        await t.pump(const Duration(milliseconds: 300));
        expect(nav, isEmpty);
        expect(find.text('Save Student & Next'), findsOneWidget);
        expect(find.text('Step 1: Add Student'), findsOneWidget);
        classes.complete(
            http.Response('[{"id":1,"name":"Grade 1","section":"A"}]', 200));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async {
                if (r.url.path.endsWith('/classes')) return classes.future;
                if (r.url.path.endsWith('/dashboard/overview'))
                  return http.Response(
                      '{"kpis":{},"recent_notices":[],"upcoming_exams":[]}',
                      200);
                return http.Response('[]', 200);
              }));
    });
  }
  testWidgets('Notice Board does not repeat itself as header shortcut',
      (t) async {
    final scaffold = GlobalKey<ScaffoldState>();
    final selected = ValueNotifier(10);
    addTearDown(selected.dispose);
    await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
        create: (_) => _Owner(),
        child: MaterialApp(
            home: ValueListenableBuilder<int>(
                valueListenable: selected,
                builder: (c, i, _) => AppShell(
                    selectedIndex: i,
                    onDestinationSelected: (x) => selected.value = x,
                    scaffoldKey: scaffold,
                    onDrawerChanged: (_) {},
                    child: const SizedBox.expand())))));
    expect(find.byTooltip('Open notice board'), findsNothing);
    selected.value = 1;
    await t.pumpAndSettle();
    expect(find.byTooltip('Open notice board'), findsOneWidget);
  });
}
