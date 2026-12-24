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
      expect(find.byKey(const ValueKey('sidebar-destination-1')),
          width >= 900 ? findsOneWidget : findsNothing);
      expect(
          tester
              .getSize(find.byKey(const ValueKey('dashboard-content-box')))
              .width,
          closeTo(width >= 900 ? width - 232 - 40 : width, 0.1));
      expect(find.byTooltip('Account menu (Asha Kumar)'), findsNothing);
      expect(find.byTooltip('Open notice board'),
          noticesAllowed ? findsOneWidget : findsNothing);
      final controlExtent = width >= 900 ? 40.0 : 48.0;
      final header =
          tester.widget<AppBar>(find.byKey(const ValueKey('home-sky-navbar')));
      expect(header.toolbarHeight, width >= 900 ? 56 : 64);
      final menu = find.ancestor(
          of: find.byIcon(Icons.menu_rounded),
          matching: find.byType(IconButton));
      if (width >= 900) {
        expect(menu, findsNothing);
        expect(header.leading, isNull);
      } else {
        expect(tester.getSize(menu), Size.square(controlExtent));
      }
      if (noticesAllowed) {
        final notice = find.ancestor(
            of: find.byIcon(AppShell.destinations[10].icon),
            matching: find.byType(IconButton));
        expect(tester.getSize(notice), Size.square(controlExtent));
        if (width < 900) {
          expect(tester.getCenter(menu).dy, tester.getCenter(notice).dy);
        }
      }

      final searchButton = find.ancestor(
          of: find.byIcon(Icons.search_rounded),
          matching: find.byType(AnimatedContainer));
      expect(tester.getSize(searchButton), Size.square(controlExtent));
      if (width < 900) {
        expect(tester.getCenter(menu).dy, tester.getCenter(searchButton).dy);
      }
      await tester.tap(find.byTooltip('Search pages'));
      await tester.pumpAndSettle();
      final input = find.byKey(const ValueKey('home-search-input'));
      expect(input, findsOneWidget);
      if (width >= 650) {
        expect(tester.getSize(input).width, greaterThan(180));
        await tester.tap(find.byTooltip('Collapse search'));
        await tester.pumpAndSettle();
        expect(input, findsNothing);
        expect(tester.getSize(searchButton), Size.square(controlExtent));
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
      if (width < 900) {
        await tester.tap(find.byTooltip('Open navigation menu'));
        await tester.pumpAndSettle();
        expect(key.currentState!.isDrawerOpen, isTrue);
      } else {
        expect(find.byTooltip('Collapse sidebar'), findsOneWidget);
        expect(key.currentState!.isDrawerOpen, isFalse);
      }
      await tester.tap(find.byKey(const ValueKey('sidebar-destination-1')));
      await tester.pumpAndSettle();
      expect(taps.last, 1);
      if (width < 900) {
        expect(find.byKey(const ValueKey('route-navbar')), findsOneWidget);
        final routeMenu = find.ancestor(
            of: find.byIcon(Icons.menu_rounded),
            matching: find.byType(IconButton));
        final routeTitle = find.byKey(const ValueKey('shell-page-title'));
        expect(
            tester.getRect(routeTitle).left - tester.getRect(routeMenu).right,
            greaterThanOrEqualTo(8),
            reason: 'Menu and title must have breathing room');
        expect(find.byTooltip('Search pages'), findsNothing);
        expect(find.byTooltip('Open notice board'),
            noticesAllowed ? findsOneWidget : findsNothing);
      }
      expect(key.currentState!.isDrawerOpen, false);
      expect(tester.takeException(), isNull);
    });
  }
}
