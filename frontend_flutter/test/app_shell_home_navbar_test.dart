import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

class _NavbarAuth extends AuthProvider {
  final bool noticesAllowed;
  _NavbarAuth(this.noticesAllowed);
  @override
  bool get isAuthenticated => true;
  @override
  UserProfile? get user => UserProfile(
        id: 7,
        email: 'teacher@example.invalid',
        fullName: 'Asha Kumar',
        userType: 'staff',
        roleKey: 'teacher',
        roleName: 'Teacher',
        permissions: [],
      );
  @override
  bool hasPermission(String permission) =>
      const {'dashboard.view', 'students.view', 'attendance.view'}
          .contains(permission) ||
      (noticesAllowed && permission == 'notices.view');
}

void main() {
  for (final width in [320.0, 390.0, 1200.0]) {
    testWidgets('home navbar search routes at ${width.toInt()}px',
        (tester) async {
      tester.view.physicalSize = Size(width, 850);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final key = GlobalKey<ScaffoldState>();
      final taps = <int>[];
      final selected = ValueNotifier(0);
      final noticesAllowed = width != 320;
      await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
        create: (_) => _NavbarAuth(noticesAllowed),
        child: MaterialApp(
          theme: width == 320 ? ThemeData.dark() : ThemeData.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(width == 320 ? 1.5 : 1),
            ),
            child: child!,
          ),
          home: ValueListenableBuilder<int>(
            valueListenable: selected,
            builder: (_, index, __) => AppShell(
              selectedIndex: index,
              onDestinationSelected: (index) {
                taps.add(index);
                selected.value = index;
              },
              scaffoldKey: key,
              onDrawerChanged: (_) {},
              child:
                  const SizedBox.expand(key: ValueKey('dashboard-content-box')),
            ),
          ),
        ),
      ));
      addTearDown(selected.dispose);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('home-sky-navbar')), findsOneWidget);
      expect(find.byKey(const ValueKey('sidebar-destination-1')), findsNothing);
      expect(
          tester
              .getSize(find.byKey(const ValueKey('dashboard-content-box')))
              .width,
          closeTo(width, 0.1));
      expect(find.byTooltip('Account menu (Asha Kumar)'), findsNothing);
      expect(find.byTooltip('Open notice board'),
          noticesAllowed ? findsOneWidget : findsNothing);
      final menu = find.ancestor(
          of: find.byIcon(Icons.menu_rounded),
          matching: find.byType(IconButton));
      expect(tester.getSize(menu), const Size(48, 48));
      if (noticesAllowed) {
        final notice = find.ancestor(
            of: find.byIcon(Icons.notifications_none_rounded),
            matching: find.byType(IconButton));
        expect(tester.getSize(notice), const Size(48, 48));
        expect(tester.getCenter(menu).dy, tester.getCenter(notice).dy);
      }

      final searchButton = find.ancestor(
          of: find.byIcon(Icons.search_rounded),
          matching: find.byType(AnimatedContainer));
      expect(tester.getSize(searchButton), const Size(48, 48));
      expect(tester.getCenter(menu).dy, tester.getCenter(searchButton).dy);
      await tester.tap(find.byTooltip('Search pages'));
      await tester.pumpAndSettle();
      final input = find.byKey(const ValueKey('home-search-input'));
      expect(input, findsOneWidget);
      if (width >= 650) {
        expect(tester.getSize(input).width, greaterThan(180));
        await tester.tap(find.byTooltip('Collapse search'));
        await tester.pumpAndSettle();
        expect(input, findsNothing);
        expect(tester.getSize(searchButton), const Size(48, 48));
        await tester.tap(find.byTooltip('Search pages'));
        await tester.pumpAndSettle();
      }
      await tester.enterText(input, 'fees');
      await tester.pumpAndSettle();
      expect(find.text('No matching pages'), findsOneWidget);
      expect(find.byKey(const ValueKey('home-search-result-8')), findsNothing);
      await tester.enterText(input, 'attendance');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('home-search-result-5')));
      await tester.pumpAndSettle();
      expect(taps, [5]);
      expect(find.byKey(const ValueKey('home-sky-navbar')), findsNothing);
      if (width >= 900)
        expect(find.byKey(const ValueKey('sidebar-destination-1')),
            findsOneWidget);
      selected.value = 0;
      await tester.pumpAndSettle();
      if (noticesAllowed) {
        await tester.tap(find.byTooltip('Open notice board'));
        await tester.pumpAndSettle();
        expect(taps, [5, 10]);
        expect(find.byTooltip('Open notice board'), findsNothing);
        selected.value = 0;
        await tester.pumpAndSettle();
      }
      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
      expect(key.currentState!.isDrawerOpen, isTrue);
      await tester.tap(find.byKey(const ValueKey('sidebar-destination-1')));
      await tester.pumpAndSettle();
      expect(taps.last, 1);
      if (width < 900) {
        expect(find.byKey(const ValueKey('route-navbar')), findsOneWidget);
        expect(find.byTooltip('Search pages'), findsNothing);
        expect(find.byTooltip('Open notice board'),
            noticesAllowed ? findsOneWidget : findsNothing);
      }
      expect(key.currentState!.isDrawerOpen, false);
      expect(tester.takeException(), isNull);
    });
  }
}
