import 'package:eduflow_app/widgets/student_form_controls.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eduflow_app/main.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/core/api_service.dart';
import 'package:eduflow_app/screens/login_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import '../tool/design_preview.dart' as preview;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppConstants.webHostOverride = 'localhost';
    ApiService().clearSession();
  });
  tearDown(() {
    AppConstants.webHostOverride = null;
    ApiService().clearSession();
  });

  Future<void> mount(WidgetTester t, AuthProvider auth,
      {bool welcome = false, bool sample = false}) async {
    await t.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
      value: auth,
      child: EduFlowApp(
          showWelcome: welcome,
          previewCredentials: sample ? preview.previewCredentials : null),
    ));
    await t.pumpAndSettle();
  }

  for (final width in [320.0, 390.0, 1200.0]) {
    testWidgets('fresh signed-out startup opens login, no workspace at $width',
        (t) async {
      t.view.physicalSize = Size(width, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final seen = <String>[];
      await http.runWithClient(() async {
        await mount(t, AuthProvider());
        expect(find.byType(LoginScreen), findsOneWidget);
        expect(find.text('Sign In / Register'), findsOneWidget);
        expect(find.byType(MainNavigationHub), findsNothing);
        expect(find.byKey(const ValueKey('fill-preview-credentials')),
            findsNothing);
        expect(seen.where((p) => p.contains('/dashboard')), isEmpty);
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async {
                seen.add(r.url.path);
                return http.Response('{}', 200);
              }));
    });
  }

  testWidgets('explicit welcome does not bypass sign-in', (t) async {
    final auth = AuthProvider();
    await mount(t, auth, welcome: true);
    expect(find.text('Welcome to EduFlow'), findsOneWidget);
    await t.tap(find.text('Get Started  ›'));
    await t.pumpAndSettle();
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(MainNavigationHub), findsNothing);
  });

  testWidgets('unreachable backend does not show an unauthenticated dashboard',
      (t) async {
    await http.runWithClient(() async {
      await mount(t, AuthProvider());
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(MainNavigationHub), findsNothing);
    }, () => MockClient((_) async => throw http.ClientException('offline')));
  });

  testWidgets(
      'sample credentials only fill fields; wrong credentials reject; explicit login and logout',
      (t) async {
    final auth = AuthProvider();
    final seen = <String>[];
    await http.runWithClient(() async {
      await mount(t, auth, sample: true);
      expect(auth.isAuthenticated, isFalse);
      final fill = find.byKey(const ValueKey('fill-preview-credentials'));
      await t.ensureVisible(fill);
      await t.tap(fill);
      await t.pumpAndSettle();
      expect(auth.isAuthenticated, isFalse);
      expect(seen.where((p) => p.endsWith('/auth/login')), isEmpty);
      final pw = find.byWidgetPredicate((w) =>
          w is TextField &&
          w.decoration?.label is StudentFormLabel &&
          (w.decoration!.label as StudentFormLabel).text == 'Password');
      await t.enterText(pw, 'wrong-sample-password');
      await t.pumpAndSettle();
      final login = find.text('Sign In to Campus  ›');
      await t.ensureVisible(login);
      await t.tap(login);
      await t.pumpAndSettle();
      expect(auth.isAuthenticated, isFalse);
      expect(seen.where((p) => p.endsWith('/auth/login')), hasLength(1));
      expect(find.byType(MainNavigationHub), findsNothing);
      await t.ensureVisible(fill);
      await t.tap(fill);
      await t.pumpAndSettle();
      await t.ensureVisible(login);
      await t.tap(login);
      await t.pumpAndSettle();
      expect(auth.isAuthenticated, isTrue);
      expect(find.byType(MainNavigationHub), findsOneWidget);
      await auth.logout();
      await t.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
      expect(find.byType(MainNavigationHub), findsNothing);
    },
        () => MockClient((r) async {
              seen.add(r.url.path);
              return preview.previewStressFixtureResponse(r);
            }));
  });

  testWidgets('valid restored production session stays signed in', (t) async {
    SharedPreferences.setMockInitialValues({'eduflow_token': 'valid-token'});
    final auth = AuthProvider();
    await http.runWithClient(() async {
      await auth.init();
      await mount(t, auth);
      expect(auth.isAuthenticated, isTrue);
      expect(find.byType(MainNavigationHub), findsOneWidget);
      await auth.logout();
      await t.pumpAndSettle();
      expect(find.byType(LoginScreen), findsOneWidget);
    },
        () => MockClient((r) async {
              if (r.url.path.endsWith('/auth/me')) {
                expect(r.headers['Authorization'], 'Bearer valid-token');
                return http.Response(
                    jsonEncode({
                      'id': 3,
                      'email': 'staff@example.invalid',
                      'full_name': 'Real Session',
                      'role_key': 'owner',
                      'permissions': []
                    }),
                    200);
              }
              if (r.url.path.endsWith('/dashboard/overview'))
                return http.Response(
                    '{"kpis":{},"recent_notices":[],"upcoming_exams":[]}', 200);
              return http.Response('[]', 200);
            }));
  });

  test(
      'both preview datasets refuse arbitrary credentials and accept only sample account',
      () async {
    for (final fixture in [
      preview.previewFixtureResponse,
      preview.previewStressFixtureResponse
    ]) {
      final bad = http.Request(
          'POST', Uri.parse('https://example.invalid/api/auth/login'))
        ..body = jsonEncode(
            {'email': 'wrong@example.invalid', 'password': 'incorrect'});
      expect((await fixture(bad)).statusCode, 401);
      final good = http.Request(
          'POST', Uri.parse('https://example.invalid/api/auth/login'))
        ..body = jsonEncode({
          'email': preview.previewCredentials.email,
          'password': preview.previewCredentials.password
        });
      expect((await fixture(good)).statusCode, 200);
    }
  });
}
