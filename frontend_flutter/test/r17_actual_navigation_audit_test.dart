import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/main.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/state/hierarchy_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import '../tool/design_preview.dart' show previewFixtureResponse;

class _Owner extends AuthProvider {
  @override
  bool get isAuthenticated => true;
  @override
  UserProfile? get user => UserProfile(
      id: 1,
      email: 'preview@example.invalid',
      fullName: 'Alex Morgan',
      userType: 'staff',
      roleKey: 'owner',
      roleName: 'Principal',
      permissions: []);
  @override
  OrgProfile? get org => OrgProfile(
      id: 1,
      name: 'Northfield Academy',
      slug: 'design-preview',
      institutionType: 'k12_school',
      currency: 'INR',
      timezone: 'Asia/Kolkata',
      subscriptionStatus: 'trial',
      planName: 'Preview');
  @override
  bool hasPermission(String _) => true;
}

void main() {
  testWidgets(
      'actual MainNavigationHub mobile drawer navigates every visible route and returns home',
      (t) async {
    t.view.physicalSize = const Size(390, 840);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await http.runWithClient(() async {
      await t.pumpWidget(MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>(create: (_) => _Owner()),
            ChangeNotifierProvider(create: (_) => HierarchyProvider())
          ],
          child: MaterialApp(
              theme: AppConstants.lightTheme,
              builder: (c, child) => MediaQuery(
                  data: MediaQuery.of(c).copyWith(disableAnimations: true),
                  child: child!),
              home: const MainNavigationHub())));
      await t.pumpAndSettle();
      for (final i in [
        ...List.generate(AppShell.destinations.length - 1, (i) => i + 1),
        0
      ]) {
        await t.tap(find.byTooltip('Open navigation menu'));
        await t.pumpAndSettle();
        final target = find.byKey(ValueKey('sidebar-destination-$i'));
        await t.ensureVisible(target);
        await t.pumpAndSettle();
        expect(target.hitTestable(), findsOneWidget, reason: 'Drawer item $i');
        await t.tap(target);
        await t.pump(const Duration(milliseconds: 500));
        await t.pump(const Duration(milliseconds: 500));
        expect(t.widget<AppShell>(find.byType(AppShell)).selectedIndex, i,
            reason: AppShell.destinations[i].title);
        expect(t.takeException(), isNull,
            reason: AppShell.destinations[i].title);
      }
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 1));
      expect(t.takeException(), isNull);
    }, () => MockClient(previewFixtureResponse));
  });
}
