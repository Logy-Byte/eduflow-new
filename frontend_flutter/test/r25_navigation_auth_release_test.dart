import 'dart:async';
import 'dart:convert';

import 'package:eduflow_app/core/api_service.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/main.dart';
import 'package:eduflow_app/screens/login_screen.dart';
import 'package:eduflow_app/screens/transport_route_screen.dart';
import 'package:eduflow_app/screens/transport_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/state/hierarchy_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:eduflow_app/widgets/theme_mode_reveal.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../tool/design_preview.dart' as preview;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppConstants.webHostOverride = 'localhost';
    ApiService().clearSession();
    preview.previewStressReset();
    preview.previewStressUseRole('owner');
  });
  tearDown(() {
    ApiService().clearSession();
    AppConstants.webHostOverride = null;
    preview.previewStressReset();
  });

  Future<void> mount(WidgetTester t, AuthProvider auth) async {
    await t.pumpWidget(MultiProvider(providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: auth),
      ChangeNotifierProvider<HierarchyProvider>(
          create: (_) => preview.previewStressHierarchyProvider()),
    ], child: const EduFlowApp()));
    await t.pumpAndSettle();
  }

  Future<void> openTransport(WidgetTester t) async {
    await t.tap(find.byTooltip('Open navigation menu'));
    await t.pumpAndSettle();
    final index =
        AppShell.destinations.indexWhere((r) => r.title == 'Transport');
    final row = find.byKey(ValueKey('sidebar-destination-$index'));
    await t.ensureVisible(row);
    await t.tap(row);
    await t.pumpAndSettle();
    expect(find.byType(TransportScreen), findsOneWidget);
    expect(find.byType(EduFlowBackButton), findsNothing,
        reason: 'sidebar destinations are root screens');
  }

  Future<void> enterStop(WidgetTester t) async {
    await t.tap(find.text('Northfield Loop').first);
    await t.pumpAndSettle();
    expect(find.byType(TransportRouteScreen), findsOneWidget);
    expect(find.byType(EduFlowBackButton), findsOneWidget);
    await t.tap(find.text('Sample Park').first);
    await t.pumpAndSettle();
    expect(find.text('Bus stop'), findsOneWidget);
    expect(find.byType(EduFlowBackButton), findsOneWidget);
  }

  for (final width in [320.0, 390.0]) {
    testWidgets(
        'actual stop -> route -> module -> Home -> Android double exit $width',
        (t) async {
      t.view.physicalSize = Size(width, 840);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final calls = <String>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, (call) async {
        calls.add(call.method);
        return null;
      });
      addTearDown(() => TestDefaultBinaryMessengerBinding
          .instance.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));
      final auth = AuthProvider();
      await http.runWithClient(() async {
        expect(
            await auth.login(preview.previewCredentials.email,
                preview.previewCredentials.password, 'design-preview'),
            isTrue);
        await mount(t, auth);
        await openTransport(t);
        // Module history belongs to the outer route. The persistent
        // workspace navigator owns nested records but starts at its root.
        final moduleContext = t.element(find.byType(TransportScreen));
        expect(
            Navigator.of(moduleContext, rootNavigator: true).canPop(), isTrue);
        expect(Navigator.of(moduleContext).canPop(), isFalse);
        await enterStop(t);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(find.byType(TransportRouteScreen), findsOneWidget);
        expect(find.text('Bus stop'), findsNothing);
        await t.tap(find.byType(EduFlowBackButton));
        await t.pumpAndSettle();
        expect(find.byType(TransportScreen), findsOneWidget);
        expect(find.byType(TransportRouteScreen), findsNothing);
        expect(find.byType(EduFlowBackButton), findsNothing);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(find.byType(TransportScreen), findsNothing);
        expect(find.text('EduFlow'), findsWidgets);
        expect(calls.where((m) => m == 'SystemNavigator.pop'), isEmpty);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(find.text('Press back again to exit'), findsOneWidget);
        expect(calls.where((m) => m == 'SystemNavigator.pop'), isEmpty);
        await t.binding.handlePopRoute();
        await t.pumpAndSettle();
        expect(calls.where((m) => m == 'SystemNavigator.pop'), hasLength(1));
        expect(t.takeException(), isNull);
      }, () => MockClient(preview.previewStressFixtureResponse));
    });
  }

  testWidgets(
      'logout while actual protected nested detail is visible destroys all protected routes',
      (t) async {
    t.view.physicalSize = const Size(390, 840);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final auth = AuthProvider();
    await http.runWithClient(() async {
      expect(
          await auth.login(preview.previewCredentials.email,
              preview.previewCredentials.password, 'design-preview'),
          isTrue);
      await mount(t, auth);
      await openTransport(t);
      await enterStop(t);
      final oldRevealKey =
          t.widget<ThemeModeReveal>(find.byType(ThemeModeReveal)).key;
      await auth.logout();
      await t.pumpAndSettle();
      expect(auth.isAuthenticated, isFalse);
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(MainNavigationHub, skipOffstage: false), findsNothing);
      expect(
          find.byType(TransportRouteScreen, skipOffstage: false), findsNothing);
      expect(find.text('Bus stop', skipOffstage: false), findsNothing);
      expect((await SharedPreferences.getInstance()).getString('eduflow_token'),
          isNull);
      final signedOutRevealKey =
          t.widget<ThemeModeReveal>(find.byType(ThemeModeReveal)).key;
      expect(signedOutRevealKey, isNot(oldRevealKey));
      expect(
          await auth.login(preview.previewCredentials.email,
              preview.previewCredentials.password, 'design-preview'),
          isTrue);
      await t.pumpAndSettle();
      final signedInAgainKey =
          t.widget<ThemeModeReveal>(find.byType(ThemeModeReveal)).key;
      expect(signedInAgainKey, isNot(signedOutRevealKey));
      expect(signedInAgainKey, isNot(oldRevealKey));
      expect(
          find.byType(TransportRouteScreen, skipOffstage: false), findsNothing);
      expect(find.byType(MainNavigationHub), findsOneWidget);
      expect(t.takeException(), isNull);
    }, () => MockClient(preview.previewStressFixtureResponse));
  });

  test('a malformed successful /auth/me cannot restore a session', () async {
    SharedPreferences.setMockInitialValues({'eduflow_token': 'stale-token'});
    final auth = AuthProvider();
    await http.runWithClient(() async {
      await auth.init();
      expect(auth.isAuthenticated, isFalse);
      expect((await SharedPreferences.getInstance()).getString('eduflow_token'),
          isNull);
    }, () => MockClient((r) async => http.Response('{}', 200)));
  });

  test('a profile with missing bearer token cannot transition to workspace',
      () async {
    final auth = AuthProvider();
    await http.runWithClient(() async {
      expect(await auth.login('sample@example.invalid', 'sample'), isFalse);
      expect(auth.isAuthenticated, isFalse);
      expect((await SharedPreferences.getInstance()).getString('eduflow_token'),
          isNull);
    },
        () => MockClient((r) async => http.Response(
            jsonEncode({
              'access_token': '',
              'user': {
                'id': 1,
                'email': 'sample@example.invalid',
                'role_key': 'owner'
              },
              'organization': {'id': 1, 'slug': 'sample'},
            }),
            200)));
  });

  test('logout invalidates a prior login request still in-flight', () async {
    final auth = AuthProvider();
    final started = Completer<void>();
    final pending = Completer<http.Response>();
    await http.runWithClient(() async {
      final login = auth.login(preview.previewCredentials.email,
          preview.previewCredentials.password, 'design-preview');
      await started.future;
      await auth.logout();
      final valid = await preview.previewStressFixtureResponse(http.Request(
          'POST', Uri.parse('https://preview.example.invalid/api/auth/login'))
        ..body = jsonEncode({
          'email': preview.previewCredentials.email,
          'password': preview.previewCredentials.password
        }));
      pending.complete(valid);
      expect(await login, isFalse);
      expect(auth.isAuthenticated, isFalse);
      expect((await SharedPreferences.getInstance()).getString('eduflow_token'),
          isNull);
    },
        () => MockClient((r) async {
              started.complete();
              return pending.future;
            }));
  });

  test('logout invalidates a prior campus switch still in-flight', () async {
    final auth = AuthProvider();
    final started = Completer<void>();
    final pending = Completer<http.Response>();
    await http.runWithClient(() async {
      expect(
          await auth.login(preview.previewCredentials.email,
              preview.previewCredentials.password, 'design-preview'),
          isTrue);
      final switching = auth.switchCampus(42);
      await started.future;
      await auth.logout();
      pending.complete(http.Response(
          jsonEncode({'access_token': 'stale-campus-token'}), 200));
      await switching;
      expect(auth.isAuthenticated, isFalse);
      expect(auth.activeCampusId, isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('eduflow_token'), isNull);
      expect(prefs.getString('eduflow_campus_id'), isNull);
    },
        () => MockClient((r) async {
              if (r.url.path.endsWith('/auth/switch-campus')) {
                started.complete();
                return pending.future;
              }
              return preview.previewStressFixtureResponse(r);
            }));
  });

  testWidgets(
      'role gate refuses forbidden module even when navigation callback is invoked directly',
      (t) async {
    t.view.physicalSize = const Size(390, 840);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final auth = AuthProvider();
    final requested = <String>[];
    await http.runWithClient(() async {
      expect(await auth.login('restricted@example.invalid', 'sample'), isTrue);
      await mount(t, auth);
      final shell = t.widget<AppShell>(find.byType(AppShell));
      shell.onDestinationSelected(
          AppShell.destinations.indexWhere((r) => r.title == 'Transport'));
      await t.pumpAndSettle();
      expect(find.byType(TransportScreen, skipOffstage: false), findsNothing);
      expect(requested.where((path) => path.contains('/transport/')), isEmpty);
      expect(t.widget<AppShell>(find.byType(AppShell)).selectedIndex, 0);
    },
        () => MockClient((r) async {
              requested.add(r.url.path);
              if (r.url.path.endsWith('/auth/login')) {
                return http.Response(
                    jsonEncode({
                      'access_token': 'restricted-token',
                      'user': {
                        'id': 8,
                        'email': 'restricted@example.invalid',
                        'full_name': 'Restricted Teacher',
                        'role_key': 'teacher',
                        'user_type': 'teacher',
                        'permissions': ['dashboard.view']
                      },
                      'organization': {
                        'id': 1,
                        'slug': 'sample',
                        'name': 'Sample School'
                      },
                      'campuses': []
                    }),
                    200);
              }
              return preview.previewStressFixtureResponse(r);
            }));
  });
}
