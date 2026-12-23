import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _TestAuth extends AuthProvider {
  int logouts = 0;
  @override
  UserProfile? get user => UserProfile(
        id: 7,
        email: 'a@example.invalid',
        fullName: 'Asha Kumar',
        userType: 'staff',
        roleKey: 'teacher',
        roleName: 'Teacher',
        permissions: [],
      );
  @override
  bool get isAuthenticated => true;
  @override
  bool hasPermission(String permission) => true;
  @override
  Future<void> logout() async {
    logouts++;
  }
}

Future<void> _mount(WidgetTester t, double width, bool reduced, _TestAuth auth,
    ValueNotifier<int> selected, GlobalKey<ScaffoldState> scaffold) async {
  t.view.physicalSize = Size(width, 820);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
    value: auth,
    child: MaterialApp(
      theme: width == 320 ? AppConstants.lightTheme : AppConstants.darkTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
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
  await t.pumpAndSettle();
}

void main() {
  for (final width in [320.0, 390.0]) {
    for (final reduced in [false, true]) {
      testWidgets('single liquid pill $width reduced=$reduced', (tester) async {
        final auth = _TestAuth();
        final selected = ValueNotifier(0);
        final scaffold = GlobalKey<ScaffoldState>();
        await _mount(tester, width, reduced, auth, selected, scaffold);
        final pill = find.byKey(const ValueKey('phone-tab-active-pill'));
        final capsule = find.byKey(const ValueKey('phone-tab-capsule'));
        final initial = tester.getRect(pill);
        expect(
            find.descendant(of: capsule, matching: find.byType(BackdropFilter)),
            findsNothing); // no live blur over scrolling content
        await tester.tap(find.byKey(const ValueKey('phone-tab-Timetable')));
        expect(
            selected.value, 4); // route changes immediately, not after spring
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 85));
        final during = tester.getRect(pill);
        expect(pill, findsOneWidget);
        final outer = tester.getRect(capsule);
        expect(during.left, greaterThanOrEqualTo(outer.left));
        expect(during.right, lessThanOrEqualTo(outer.right));
        expect(during.center.dy, closeTo(initial.center.dy, .1));
        if (!reduced) {
          expect(during.width, greaterThan(initial.width + 1));
          expect(during.height, lessThan(initial.height));
        } else {
          final dest =
              tester.getRect(find.byKey(const ValueKey('phone-tab-Timetable')));
          expect(during.left, closeTo(dest.left, .01));
          expect(during.right, closeTo(dest.right, .01));
          expect(during.top, closeTo(dest.top, .01));
          expect(during.bottom, closeTo(dest.bottom, .01));
        }
        // Retarget before spring settlement; one render element and no ghost.
        await tester.tap(find.byKey(const ValueKey('phone-tab-Students')));
        expect(selected.value, 1);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 65));
        expect(pill, findsOneWidget);
        expect(tester.getRect(pill).left, greaterThanOrEqualTo(outer.left));
        expect(tester.getRect(pill).right, lessThanOrEqualTo(outer.right));
        await tester.pumpAndSettle();
        final aligned =
            tester.getRect(find.byKey(const ValueKey('phone-tab-Students')));
        expect(tester.getRect(pill).left, closeTo(aligned.left, .1));
        expect(tester.getRect(pill).width, closeTo(aligned.width, .1));
        expect(tester.getRect(pill).height, closeTo(48, .1));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        selected.dispose();
        auth.dispose();
      });
    }
  }

  testWidgets('header avatar removed, drawer retains real account actions',
      (tester) async {
    final auth = _TestAuth();
    final selected = ValueNotifier(0);
    final scaffold = GlobalKey<ScaffoldState>();
    await _mount(tester, 390, false, auth, selected, scaffold);
    for (final route in [0, 5]) {
      selected.value = route;
      await tester.pumpAndSettle();
      expect(find.byTooltip('Account menu (Asha Kumar)'), findsNothing);
      expect(find.byTooltip('Open navigation menu'), findsOneWidget);
      expect(find.byTooltip('Search pages'),
          route == 0 ? findsOneWidget : findsNothing);
      expect(find.byTooltip('Open notice board'), findsOneWidget);
    }
    scaffold.currentState!.openDrawer();
    await tester.pumpAndSettle();
    expect(find.text('Change Password'), findsNothing);
    expect(find.byTooltip('Light Mode'), findsOneWidget);
    expect(find.text('Logout'), findsOneWidget);
    await tester.tap(find.text('Logout'));
    await tester.pumpAndSettle();
    expect(auth.logouts, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    selected.dispose();
    auth.dispose();
  });

  testWidgets('header search popup is anchored and dismissible',
      (tester) async {
    final auth = _TestAuth();
    final selected = ValueNotifier(0);
    final scaffold = GlobalKey<ScaffoldState>();
    await _mount(tester, 390, false, auth, selected, scaffold);
    await tester.tap(find.byTooltip('Search pages'));
    await tester.pumpAndSettle();
    final popup = find.byKey(const ValueKey('home-search-header-popup'));
    expect(popup, findsOneWidget);
    expect(
        find.descendant(
            of: find.byType(AppBar),
            matching: find.byKey(const ValueKey('home-search-input'))),
        findsOneWidget);
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.getRect(popup).height, lessThan(380));
    final panel = tester.getRect(popup);
    final field =
        tester.getRect(find.byKey(const ValueKey('home-search-field')));
    expect(panel.width, closeTo(field.width, 1));
    expect(panel.left, closeTo(field.left, 1));
    expect(panel.left, greaterThanOrEqualTo(8));
    expect(panel.right, lessThanOrEqualTo(382));
    expect(find.byTooltip('Clear search'), findsNothing);
    await tester.enterText(
        find.byKey(const ValueKey('home-search-input')), 'Students');
    await tester.pumpAndSettle();
    expect(find.byTooltip('Clear search'), findsOneWidget);
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Clear search'), findsNothing);
    expect(find.byKey(const ValueKey('home-sky-navbar')), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(popup, findsNothing);
    expect(find.byTooltip('Search pages'), findsOneWidget);
    expect(selected.value, 0);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
    selected.dispose();
    auth.dispose();
  });
}
