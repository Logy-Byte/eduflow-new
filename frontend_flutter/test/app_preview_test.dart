import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eduflow_app/main.dart';
import 'package:eduflow_app/state/auth_provider.dart';

void main() {
  testWidgets('welcome splash continues to live dashboard data without sign-in',
      (tester) async {
    await http.runWithClient(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => AuthProvider(),
          child: const EduFlowApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Welcome to EduFlow'), findsOneWidget);
      expect(find.text('Get Started  ›'), findsOneWidget);
      expect(find.text('Sign In / Register'), findsNothing);

      await tester.tap(find.text('Get Started  ›'));
      await tester.pumpAndSettle();

      expect(find.text('37'), findsOneWidget);
      expect(find.text('1248'), findsNothing);
      expect(find.text('Sign In / Register'), findsNothing);
      expect(find.text('View All  ›'), findsNothing);
    }, () {
      return MockClient((_) async => http.Response(
            jsonEncode({
              'kpis': {
                'total_students': 37,
                'total_teachers': 9,
                'total_classes': 4,
                'today_attendance_percent': 92,
              },
              'recent_notices': [],
              'upcoming_exams': [],
            }),
            200,
            headers: {'content-type': 'application/json'},
          ));
    });
  });

  testWidgets('dashboard remains visible when the server cannot be reached',
      (tester) async {
    await http.runWithClient(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => AuthProvider(),
          child: const EduFlowApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Get Started  ›'));
      await tester.pumpAndSettle();

      expect(
        find.text(
            "Couldn't reach the server. Check your connection and try again."),
        findsOneWidget,
      );
      expect(find.text('Quick Actions'), findsOneWidget);
      expect(find.text('Retry'), findsOneWidget);
      expect(find.text('1248'), findsNothing);
    }, () {
      return MockClient((_) async => throw http.ClientException('offline'));
    });
  });

  testWidgets('a 401 offers sign-in on demand and reloads the dashboard',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await http.runWithClient(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => AuthProvider(),
          child: const EduFlowApp(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Get Started  ›'));
      await tester.pumpAndSettle();

      expect(find.text('Not authenticated'), findsOneWidget);
      expect(find.text('Sign In'), findsOneWidget);
      expect(find.text('Sign In / Register'), findsNothing);

      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();
      expect(find.text('Sign In / Register'), findsOneWidget);

      final emailField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.labelText == 'Email Address',
      );
      final passwordField = find.byWidgetPredicate(
        (widget) =>
            widget is TextField && widget.decoration?.labelText == 'Password',
      );
      await tester.enterText(emailField, 'admin@example.com');
      await tester.enterText(passwordField, 'correct-horse');
      await tester.tap(find.text('Sign In to Campus  ›'));
      await tester.pumpAndSettle();

      expect(find.text('37'), findsOneWidget);
      expect(find.text('Not authenticated'), findsNothing);
    }, () {
      return MockClient((request) async {
        if (request.url.path.endsWith('/auth/login')) {
          return http.Response(
            jsonEncode({
              'access_token': 'test-token',
              'user': {
                'id': 1,
                'email': 'admin@example.com',
                'full_name': 'Test Admin',
                'user_type': 'staff',
                'role_key': 'owner',
                'role_name': 'Owner',
                'campus_id': 1,
                'permissions': [],
              },
              'organization': {
                'id': 1,
                'name': 'Test School',
                'slug': 'test-school',
                'institution_type': 'k12_school',
                'currency': 'INR',
                'timezone': 'Asia/Kolkata',
                'subscription_status': 'trial',
                'plan_name': 'Test',
              },
              'campuses': [
                {'id': 1, 'name': 'Main Campus', 'is_main': true},
              ],
            }),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        if (request.url.path.endsWith('/dashboard/overview')) {
          if (request.headers['Authorization'] != 'Bearer test-token') {
            return http.Response(
              '{"detail":"Not authenticated"}',
              401,
              headers: {'content-type': 'application/json'},
            );
          }
          return http.Response(
            jsonEncode({
              'kpis': {'total_students': 37},
              'recent_notices': [],
              'upcoming_exams': [],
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
