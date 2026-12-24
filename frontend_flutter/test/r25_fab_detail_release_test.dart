import 'package:flutter/material.dart';
import 'dart:convert';
import 'package:eduflow_app/widgets/eduflow_paginator.dart';
import 'package:eduflow_app/widgets/eduflow_module_scaffold.dart';
import 'package:eduflow_app/widgets/service_directory_controls.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/state/hierarchy_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:eduflow_app/widgets/module_directory_row.dart';
import 'package:eduflow_app/screens/substitution_screen.dart';
import 'package:eduflow_app/screens/transport_screen.dart';
import 'package:eduflow_app/screens/transport_route_screen.dart';
import 'package:eduflow_app/screens/fees_screen.dart';
import 'package:eduflow_app/screens/settings_screen.dart';
import 'package:eduflow_app/screens/notification_policy_screen.dart';
import 'package:eduflow_app/screens/programmes_screen.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:eduflow_app/widgets/eduflow_form_sheet.dart';
import '../tool/design_preview.dart'
    show
        previewStressFixtureResponse,
        previewStressHierarchyProvider,
        previewStressReset,
        previewStressUseRole;

class _Owner extends AuthProvider {
  @override
  bool get isAuthenticated => true;
  @override
  UserProfile? get user => UserProfile(
      id: 1,
      email: 'preview@example.invalid',
      fullName: 'Sample tester',
      userType: 'staff',
      roleKey: 'owner',
      roleName: 'Owner',
      permissions: []);
  @override
  OrgProfile? get org => OrgProfile(
      id: 1,
      name: 'Sample School',
      slug: 'design-preview',
      institutionType: 'k12_school',
      currency: 'INR',
      timezone: 'Asia/Kolkata',
      subscriptionStatus: 'trial',
      planName: 'Preview');
  @override
  bool hasPermission(String _) => true;
}

Widget _host(String route, Widget page, bool dark) => MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(create: (_) => _Owner()),
        ChangeNotifierProvider<HierarchyProvider>(
            create: (_) => previewStressHierarchyProvider()),
      ],
      child: MaterialApp(
        theme: dark ? AppConstants.darkTheme : AppConstants.lightTheme,
        home: AppShell(
            selectedIndex:
                AppShell.destinations.indexWhere((r) => r.title == route),
            onDestinationSelected: (_) {},
            scaffoldKey: GlobalKey<ScaffoldState>(),
            onDrawerChanged: (_) {},
            child: page),
      ),
    );

void main() {
  for (final width in [390.0, 853.0, 1920.0]) {
    testWidgets('settings notification child owns Back at $width', (t) async {
      previewStressReset();
      previewStressUseRole('owner');
      addTearDown(previewStressReset);
      t.view.physicalSize = Size(width, 1138);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await http.runWithClient(() async {
        await t.pumpWidget(_host('Settings', const SettingsScreen(), false));
        await t.pumpAndSettle();
        final control = find.text('Notification policy');
        await t.ensureVisible(control);
        await t.tap(control);
        await t.pumpAndSettle();
        expect(find.byType(NotificationPolicyScreen), findsOneWidget);
        expect(find.byType(EduFlowBackButton).hitTestable(), findsOneWidget);
        expect(find.byType(AppBar), findsOneWidget);
        if (width >= 900) {
          expect(
              find
                  .byKey(const ValueKey('sidebar-destination-12'))
                  .hitTestable(),
              findsOneWidget);
        }
        await t.tap(find.byType(EduFlowBackButton));
        await t.pumpAndSettle();
        expect(find.byType(SettingsScreen), findsOneWidget);
        expect(t.takeException(), isNull);
      }, () => MockClient(previewStressFixtureResponse));
    });
  }
  testWidgets('tablet programme pager clears FAB at reached footer', (t) async {
    previewStressReset();
    previewStressUseRole('owner');
    addTearDown(previewStressReset);
    t.view.physicalSize = const Size(853, 1138);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await http.runWithClient(() async {
      await t.pumpWidget(_host('Programmes', const ProgrammesScreen(), false));
      await t.pumpAndSettle();
      final list = find
          .descendant(
              of: find.byType(ProgrammesScreen),
              matching: find.byWidgetPredicate((w) =>
                  w is Scrollable && w.axisDirection == AxisDirection.down))
          .first;
      final pos = t.state<ScrollableState>(list).position;
      for (var i = 0; i < 5; i++) {
        pos.jumpTo(pos.maxScrollExtent);
        await t.pumpAndSettle();
      }
      final next = find.byTooltip('Next page');
      final fab = find.byType(FloatingActionButton);
      expect(next.hitTestable(), findsOneWidget);
      expect(t.getRect(next).overlaps(t.getRect(fab)), isFalse);
      await t.tap(next);
      await t.pumpAndSettle();
      expect(find.text('Page 2 / 2'), findsOneWidget);
      expect(t.takeException(), isNull);
    }, () => MockClient(previewStressFixtureResponse));
  });

  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets(
          'Transport all five tabs scroll beneath dock and paginate $width dark=$dark',
          (t) async {
        previewStressReset();
        previewStressUseRole('owner');
        addTearDown(previewStressReset);
        t.view.physicalSize = Size(width, 840);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await http.runWithClient(() async {
          await t.pumpWidget(_host('Transport', const TransportScreen(), dark));
          await t.pumpAndSettle();
          final expected = <String, int>{};
          for (final entry in <String, String>{
            'Routes': '/transport/routes',
            'Buses': '/transport/vehicles',
            'Riders': '/transport/assignments',
            'Fees': '/transport-billing/preview',
            'Live': '/transport/live',
          }.entries) {
            final res = await previewStressFixtureResponse(http.Request(
                'GET',
                Uri.parse(
                    'https://preview.example.invalid/api${entry.value}')));
            final parsed = jsonDecode(res.body);
            final rows = parsed is List
                ? parsed
                : parsed[entry.key == 'Fees' ? 'rows' : 'vehicles'] as List;
            expected[entry.key] = rows.length;
          }
          for (final tab in expected.keys) {
            final label = find.text(tab).first;
            await t.ensureVisible(label);
            await t.tap(label);
            await t.pumpAndSettle();
            final search = find.byType(ServiceDirectorySearch);
            expect(search, findsOneWidget, reason: '$tab has one search');
            expect(t.getRect(search).bottom,
                lessThanOrEqualTo(t.getRect(label).top),
                reason: '$tab search is above the tabs');
            final paged = find.byType(EduFlowPagedModuleList);
            expect(paged, findsOneWidget, reason: tab);
            final list = find
                .descendant(of: paged, matching: find.byType(ListView))
                .first;
            final capsule = find.byKey(const ValueKey('phone-tab-capsule'));
            expect(t.getRect(list).bottom,
                greaterThan(t.getRect(capsule).center.dy),
                reason:
                    '$tab paints behind the floating nav, not above an opaque strip');
            final pagedList = t.widget<EduFlowPagedModuleList>(paged);
            expect(pagedList.totalItems, expected[tab]);
            expect(expected[tab]!, greaterThan(20));
            final position = t
                .state<ScrollableState>(find
                    .descendant(of: list, matching: find.byType(Scrollable))
                    .first)
                .position;
            for (var i = 0; i < 5; i++) {
              position.jumpTo(position.maxScrollExtent);
              await t.pumpAndSettle();
            }
            final paginator = find.byType(EduFlowPaginator);
            expect(paginator, findsOneWidget, reason: tab);
            expect(t.widget<EduFlowPaginator>(paginator).totalItems,
                expected[tab]);
            final next = find.byTooltip('Next page');
            expect(next.hitTestable(), findsOneWidget,
                reason: '$tab next page is visible');
            final fab = find.byType(FloatingActionButton);
            if (fab.evaluate().isNotEmpty) {
              expect(t.getRect(next).bottom,
                  lessThanOrEqualTo(t.getRect(fab).top + 1));
            } else {
              expect(t.getRect(next).bottom,
                  lessThanOrEqualTo(t.getRect(capsule).top + 1));
            }
            await t.tap(next);
            await t.pumpAndSettle();
            final pageTwo = find.byType(EduFlowPagedModuleList);
            final secondList = find
                .descendant(of: pageTwo, matching: find.byType(ListView))
                .first;
            final secondPosition = t
                .state<ScrollableState>(find
                    .descendant(
                        of: secondList, matching: find.byType(Scrollable))
                    .first)
                .position;
            expect(secondPosition.pixels, closeTo(0, 1),
                reason: '$tab next page resets scroll');
            for (var i = 0; i < 5; i++) {
              secondPosition.jumpTo(secondPosition.maxScrollExtent);
              await t.pumpAndSettle();
            }
            expect(
                t.widget<EduFlowPaginator>(find.byType(EduFlowPaginator)).page,
                1);
            expect(find.text('21–${expected[tab]} of ${expected[tab]}'),
                findsOneWidget);
            if (tab == 'Routes') {
              await t.enterText(
                  find
                      .descendant(
                          of: find.byType(ServiceDirectorySearch),
                          matching: find.byType(TextField))
                      .first,
                  'Northfield');
              await t.pumpAndSettle();
              expect(find.text('Northfield Loop'), findsOneWidget);
              expect(find.byType(EduFlowPaginator), findsNothing,
                  reason: 'search changes reset pagination');
            }
            expect(t.takeException(), isNull, reason: tab);
          }
        }, () => MockClient(previewStressFixtureResponse));
      });
    }
  }
  for (final profile in [const Size(768, 430), const Size(1024, 768)]) {
    testWidgets(
        'Transport every tab remains usable at ${profile.width}x${profile.height}',
        (t) async {
      previewStressReset();
      previewStressUseRole('owner');
      addTearDown(previewStressReset);
      t.view.physicalSize = profile;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await http.runWithClient(() async {
        await t.pumpWidget(_host('Transport', const TransportScreen(), false));
        await t.pumpAndSettle();
        for (final tab in ['Routes', 'Buses', 'Riders', 'Fees', 'Live']) {
          final label = find.text(tab).first;
          await t.ensureVisible(label);
          await t.tap(label);
          await t.pumpAndSettle();
          final paged = find.byType(EduFlowPagedModuleList);
          expect(paged, findsOneWidget, reason: tab);
          final list =
              find.descendant(of: paged, matching: find.byType(ListView)).first;
          expect(t.getRect(list).height, greaterThan(60), reason: tab);
          final position = t
              .state<ScrollableState>(find
                  .descendant(of: list, matching: find.byType(Scrollable))
                  .first)
              .position;
          for (var i = 0; i < 5; i++) {
            position.jumpTo(position.maxScrollExtent);
            await t.pumpAndSettle();
          }
          expect(find.byTooltip('Next page').hitTestable(), findsOneWidget,
              reason: tab);
          expect(t.takeException(), isNull, reason: tab);
        }
      }, () => MockClient(previewStressFixtureResponse));
    });
  }
  testWidgets('Transport nested riders paginate and search resets correctly',
      (t) async {
    previewStressReset();
    previewStressUseRole('owner');
    addTearDown(previewStressReset);
    t.view.physicalSize = const Size(390, 840);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await http.runWithClient(() async {
      await t.pumpWidget(_host('Transport', const TransportScreen(), false));
      await t.pumpAndSettle();
      await t.tap(find.text('Northfield Loop').first);
      await t.pumpAndSettle();
      final riders = find.byKey(const ValueKey('route-riders-pages'));
      expect(riders, findsOneWidget);
      expect(t.widget<EduFlowPagedSection>(riders).totalItems, greaterThan(20));
      final pager =
          find.descendant(of: riders, matching: find.byType(EduFlowPaginator));
      await t.ensureVisible(pager);
      await t.pumpAndSettle();
      final next =
          find.descendant(of: pager, matching: find.byTooltip('Next page'));
      await t.tap(next);
      await t.pumpAndSettle();
      expect(t.widget<EduFlowPaginator>(pager).page, 1);
      // Search is a lazily constructed row at the top of the detail ListView.
      // Scroll the actual route viewport back to it, as a user would.
      final routeList = find
          .descendant(
              of: find.byType(TransportRouteScreen),
              matching: find.byType(ListView))
          .first;
      final position = t
          .state<ScrollableState>(find
              .descendant(of: routeList, matching: find.byType(Scrollable))
              .first)
          .position;
      position.jumpTo(position.minScrollExtent);
      await t.pumpAndSettle();
      final search = find
          .descendant(
              of: find.byType(ServiceDirectorySearch),
              matching: find.byType(TextField))
          .first;
      await t.ensureVisible(search);
      await t.enterText(search, 'nothing-matches-this');
      await t.pumpAndSettle();
      expect(find.text('No students match that search.'), findsOneWidget);
      expect(pager, findsNothing);
      await t.enterText(search, '');
      await t.pumpAndSettle();
      expect(t.widget<EduFlowPaginator>(pager).page, 0);
      expect(t.takeException(), isNull);
    }, () => MockClient(previewStressFixtureResponse));
  });
  for (final width in [320.0, 390.0, 1024.0]) {
    for (final dark in [false, true]) {
      for (final route in ['Teacher substitution', 'Transport']) {
        testWidgets(
            'actual $route scroll viewport and final row stay reachable $width dark=$dark',
            (t) async {
          previewStressReset();
          previewStressUseRole('owner');
          addTearDown(previewStressReset);
          t.view.physicalSize = Size(width, 840);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.reset);
          await http.runWithClient(() async {
            await t.pumpWidget(_host(
                route,
                route == 'Transport'
                    ? const TransportScreen()
                    : const SubstitutionScreen(),
                dark));
            await t.pumpAndSettle();
            final fab = find.byType(FloatingActionButton);
            expect(fab, findsOneWidget);
            final scroll = find
                .descendant(
                    of: find.byType(route == 'Transport'
                        ? TransportScreen
                        : SubstitutionScreen),
                    matching: find.byType(ListView))
                .first;
            expect(scroll, findsOneWidget);
            final listRect = t.getRect(scroll);
            final fabRect = t.getRect(fab);
            // The visible list should run alongside the FAB, not clip above it.
            expect(listRect.bottom, greaterThan(fabRect.center.dy));
            final position = t
                .state<ScrollableState>(find
                    .descendant(of: scroll, matching: find.byType(Scrollable))
                    .first)
                .position;
            expect(position.maxScrollExtent, greaterThan(0));
            // Drag on the unoccupied left part of the line containing the FAB.
            await t.dragFrom(Offset(listRect.left + 24, fabRect.center.dy),
                const Offset(0, -180));
            await t.pumpAndSettle();
            expect(position.pixels, greaterThan(20));
            expect(t.widget<FloatingActionButton>(fab).isExtended, false);
            // Scroll to end and prove the last actual menu target sits above the FAB.
            position.jumpTo(position.maxScrollExtent);
            await t.pumpAndSettle();
            final tooltip =
                route == 'Transport' ? 'Route actions' : 'Cover actions';
            final menu = find.byTooltip(tooltip).hitTestable().last;
            expect(menu, findsOneWidget);
            expect(t.getRect(menu).bottom,
                lessThanOrEqualTo(t.getRect(fab).top + 1));
            await t.tap(menu);
            await t.pumpAndSettle();
            expect(find.text('View details'), findsOneWidget);
            await t.tap(find.text('View details'));
            await t.pumpAndSettle();
            if (route == 'Transport') {
              expect(find.byType(TransportRouteScreen), findsOneWidget);
              expect(find.byTooltip('Edit route'), findsOneWidget);
              expect(find.byType(EduFlowBackButton), findsOneWidget);
            } else {
              expect(find.text('Substitution details'), findsOneWidget);
            }
            expect(t.takeException(), isNull);
          }, () => MockClient(previewStressFixtureResponse));
        });
      }
      testWidgets(
          'substitution removal is filled red, right anchored and confirmed $width $dark',
          (t) async {
        previewStressReset();
        previewStressUseRole('owner');
        addTearDown(previewStressReset);
        t.view.physicalSize = Size(width, 840);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        var deleted = 0;
        await http.runWithClient(() async {
          await t.pumpWidget(
              _host('Teacher substitution', const SubstitutionScreen(), dark));
          await t.pumpAndSettle();
          final row = find.byType(ModuleDirectoryRow).first;
          await t.tap(row);
          await t.pumpAndSettle();
          final action = find.widgetWithText(FilledButton, 'Remove cover');
          expect(action, findsOneWidget);
          final button = t.widget<FilledButton>(action);
          final cs = Theme.of(t.element(action)).colorScheme;
          expect(button.style!.backgroundColor!.resolve({}), cs.error);
          final card =
              find.ancestor(of: action, matching: find.byType(Wrap)).first;
          expect(t.getRect(action).right, closeTo(t.getRect(card).right, 1));
          await t.tap(action);
          await t.pumpAndSettle();
          expect(find.text('Remove cover?'), findsOneWidget);
          expect(deleted, 0);
          await t.tap(find.text('Cancel'));
          await t.pumpAndSettle();
          expect(deleted, 0);
          // Cancelling leaves the same selected substitution detail visible.
          expect(find.widgetWithText(FilledButton, 'Remove cover'),
              findsOneWidget);
          await t.tap(find.widgetWithText(FilledButton, 'Remove cover'));
          await t.pumpAndSettle();
          await t.tap(find.descendant(
              of: find.byType(AlertDialog),
              matching: find.widgetWithText(FilledButton, 'Remove cover')));
          await t.pumpAndSettle();
          expect(deleted, 1);
          expect(t.takeException(), isNull);
        },
            () => MockClient((r) async {
                  if (r.method == 'DELETE' &&
                      r.url.path.contains('/substitutions/')) deleted++;
                  return previewStressFixtureResponse(r);
                }));
      });
    }
  }
  testWidgets(
      'actual unpaid invoice opens filled payment action without writing',
      (t) async {
    previewStressReset();
    previewStressUseRole('owner');
    addTearDown(previewStressReset);
    t.view.physicalSize = const Size(390, 840);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var writes = 0;
    await http.runWithClient(() async {
      await t.pumpWidget(_host('Fees & Billing', const FeesScreen(), false));
      await t.pumpAndSettle();
      final scroll = find
          .descendant(
              of: find.byType(FeesScreen), matching: find.byType(Scrollable))
          .first;
      await t.scrollUntilVisible(find.byTooltip('Invoice actions').first, 320,
          scrollable: scroll);
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Invoice actions').first);
      await t.pumpAndSettle();
      await t.tap(find.text('View details'));
      await t.pumpAndSettle();
      expect(find.text('Transaction details'), findsOneWidget);
      final action = find.widgetWithText(FilledButton, 'Collect payment');
      expect(action, findsOneWidget);
      final wrap = find.ancestor(of: action, matching: find.byType(Wrap)).first;
      expect(t.getRect(action).right, closeTo(t.getRect(wrap).right, 1));
      expect(find.textContaining('₹'), findsWidgets);
      expect(find.text('Balance due'), findsWidgets);
      await t.tap(action);
      await t.pumpAndSettle();
      expect(writes, 0);
      expect(find.text('Collect Fee Payment'), findsOneWidget);
      final field = find
          .descendant(
              of: find.byType(EduFlowFormSheet),
              matching: find.byType(TextField))
          .first;
      await t.enterText(field, 'NaN');
      await t.pumpAndSettle();
      expect(
          t
              .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Record Payment'))
              .onPressed,
          isNull);
      expect(find.text('Enter an amount greater than zero.'), findsOneWidget);
      expect(writes, 0);
      await t.tap(find.text('Cancel').last);
      await t.pumpAndSettle();
      expect(writes, 0);
      expect(find.text('Transaction details'), findsOneWidget,
          reason: 'cancel preserves the read-only invoice');
      expect(t.takeException(), isNull);
    },
        () => MockClient((r) async {
              if (r.method == 'POST' && r.url.path.contains('/payments'))
                writes++;
              return previewStressFixtureResponse(r);
            }));
  });
}
