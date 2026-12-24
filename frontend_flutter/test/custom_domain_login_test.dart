import 'package:eduflow_app/widgets/student_form_controls.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eduflow_app/core/api_service.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/main.dart';
import 'package:eduflow_app/screens/login_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';

void main() {
  tearDown(() {
    AppConstants.webHostOverride = null;
    ApiService().clearSession();
  });

  testWidgets(
      'custom domain opens directly on Sign In, hides subdomain & register tab, and overrides stale slug',
      (tester) async {
    SharedPreferences.setMockInitialValues({'eduflow_slug': 'wrong-old-slug'});
    AppConstants.webHostOverride = 'portal.stxaviers.edu';

    String? loginTenantHostHeader;
    String? loginTenantSlugHeader;

    await http.runWithClient(() async {
      final auth = AuthProvider();
      await auth.init();

      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: const EduFlowApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Should skip generic EduFlow welcome splash and show custom-domain login directly.
      expect(find.text('Welcome to EduFlow'), findsNothing);
      expect(find.text('Register School'), findsNothing);
      expect(find.text('Institution Subdomain'), findsNothing);
      expect(find.text('Institution Subdomain (Optional)'), findsNothing);
      expect(find.byKey(const Key('tenant-domain-banner')), findsOneWidget);
      expect(find.textContaining('St. Xavier'), findsWidgets);
      expect(find.text('portal.stxaviers.edu'), findsOneWidget);

      final emailField = find.byWidgetPredicate(
        (w) =>
            w is TextField &&
            w.decoration?.label is StudentFormLabel &&
            (w.decoration!.label as StudentFormLabel).text == 'Email Address',
      );
      final passwordField = find.byWidgetPredicate(
        (w) =>
            w is TextField &&
            w.decoration?.label is StudentFormLabel &&
            (w.decoration!.label as StudentFormLabel).text == 'Password',
      );
      await tester.enterText(emailField, 'principal@stxaviers.edu');
      await tester.enterText(passwordField, 'secret123');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign In to Campus  ›'));
      await tester.pumpAndSettle();

      expect(loginTenantHostHeader, 'portal.stxaviers.edu');
      expect(loginTenantSlugHeader, isNull);
      expect(auth.isAuthenticated, isTrue);

      // Signing out returns straight to the school Sign In screen rather than 401 dashboard errors.
      await auth.logout();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tenant-domain-banner')), findsOneWidget);
      expect(find.text('Not authenticated'), findsNothing);
    }, () {
      return MockClient((req) async {
        if (req.url.path.endsWith('/auth/tenant-context')) {
          return http.Response(
            jsonEncode({
              'scoped': true,
              'mode': 'custom_domain',
              'host': 'portal.stxaviers.edu',
              'slug': 'stxaviers',
              'name': 'St. Xavier Academy',
              'dns_verified': true,
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path.endsWith('/auth/login')) {
          loginTenantHostHeader = req.headers['X-Tenant-Host'];
          loginTenantSlugHeader = req.headers['X-Tenant-Slug'];
          return http.Response(
            jsonEncode({
              'access_token': 'jwt-custom-domain',
              'user': {
                'id': 1,
                'email': 'principal@stxaviers.edu',
                'full_name': 'Principal',
                'user_type': 'owner',
                'role_key': 'owner',
                'role_name': 'Owner',
                'campus_id': 1,
                'permissions': [],
              },
              'organization': {
                'id': 1,
                'name': 'St. Xavier Academy',
                'slug': 'stxaviers',
                'custom_domain': 'portal.stxaviers.edu',
                'dns_verified': true,
                'institution_type': 'k12_school',
                'currency': 'INR',
                'timezone': 'Asia/Kolkata',
                'subscription_status': 'active',
                'plan_name': 'Academy',
              },
              'campuses': [
                {'id': 1, 'name': 'Main Campus', 'is_main': true},
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path.endsWith('/dashboard/overview')) {
          return http.Response(
            jsonEncode(
                {'kpis': {}, 'recent_notices': [], 'upcoming_exams': []}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('[]', 200);
      });
    });
  });

  testWidgets(
      'tenant subdomain auto-detects slug, hides subdomain input, and sends X-Tenant-Slug',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    AppConstants.webHostOverride = 'greenwood.eduflow.logybyte.in';

    String? loginSlugHeader;
    String? loginHostHeader;

    await http.runWithClient(() async {
      final auth = AuthProvider();
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: const MaterialApp(home: LoginScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Institution Subdomain (Optional)'), findsNothing);
      expect(find.text('Register School'), findsNothing);
      expect(find.text('greenwood.eduflow.logybyte.in'), findsOneWidget);

      final emailField = find.byWidgetPredicate(
        (w) =>
            w is TextField &&
            w.decoration?.label is StudentFormLabel &&
            (w.decoration!.label as StudentFormLabel).text == 'Email Address',
      );
      final passwordField = find.byWidgetPredicate(
        (w) =>
            w is TextField &&
            w.decoration?.label is StudentFormLabel &&
            (w.decoration!.label as StudentFormLabel).text == 'Password',
      );
      await tester.enterText(emailField, 'teacher@greenwood.edu');
      await tester.enterText(passwordField, 'secret123');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign In to Campus  ›'));
      await tester.pumpAndSettle();

      expect(loginSlugHeader, 'greenwood');
      expect(loginHostHeader, 'greenwood.eduflow.logybyte.in');
    }, () {
      return MockClient((req) async {
        if (req.url.path.endsWith('/auth/tenant-context')) {
          return http.Response(
            jsonEncode({
              'scoped': true,
              'mode': 'subdomain',
              'host': 'greenwood.eduflow.logybyte.in',
              'slug': 'greenwood',
              'name': 'Greenwood High',
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (req.url.path.endsWith('/auth/login')) {
          loginSlugHeader = req.headers['X-Tenant-Slug'];
          loginHostHeader = req.headers['X-Tenant-Host'];
          return http.Response(
            jsonEncode({
              'access_token': 'jwt-sub',
              'user': {
                'id': 2,
                'email': 'teacher@greenwood.edu',
                'full_name': 'Teacher',
                'user_type': 'teacher',
                'role_key': 'teacher',
                'role_name': 'Teacher',
                'campus_id': 1,
                'permissions': [],
              },
              'organization': {
                'id': 2,
                'name': 'Greenwood High',
                'slug': 'greenwood',
                'institution_type': 'k12_school',
                'currency': 'INR',
                'timezone': 'Asia/Kolkata',
                'subscription_status': 'active',
                'plan_name': 'Starter',
              },
              'campuses': [],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('[]', 200);
      });
    });
  });
}
