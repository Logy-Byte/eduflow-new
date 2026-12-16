import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/core/tier_theme.dart';
import 'package:eduflow_app/screens/platform_governance_screen.dart';
import 'package:eduflow_app/screens/staff_operations_screen.dart';
import 'package:eduflow_app/screens/student_services_screen.dart';
import 'package:eduflow_app/screens/teachers_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/tier_architecture_widgets.dart';

class _TestAuth extends AuthProvider {
  @override
  bool get isAuthenticated => true;

  @override
  UserProfile? get user => UserProfile(
        id: 1,
        email: 'admin@greenwood.edu',
        fullName: 'Principal Maya',
        userType: 'owner',
        roleKey: 'owner',
        roleName: 'Owner',
        permissions: const ['teachers.view', 'teachers.manage', 'students.view', 'settings.manage'],
      );

  @override
  OrgProfile? get org => OrgProfile(
        id: 1,
        name: 'Greenwood Academy',
        slug: 'greenwood',
        institutionType: 'k12_school',
        currency: 'INR',
        timezone: 'Asia/Kolkata',
        subscriptionStatus: 'active',
        planName: 'Academy',
      );

  @override
  bool hasPermission(String perm) => true;
}

void main() {
  testWidgets('TierArchitectureBanner renders all 8 tiers and dispatches taps',
      (tester) async {
    TierLevel? tapped;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TierArchitectureBanner(
            activeTier: TierLevel.organization,
            institutionType: 'k12_school',
            organizationName: 'Greenwood Academy',
            onTierSelected: (t) => tapped = t,
          ),
        ),
      ),
    );

    expect(find.text('8-TIER ARCHITECTURE'), findsOneWidget);
    expect(find.text('School Groups / Chains'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tier-pill-7')));
    expect(tapped, TierLevel.staffOps);
  });

  testWidgets('PlatformGovernanceScreen degrades gracefully on 403 tenant scope',
      (tester) async {
    await http.runWithClient(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => _TestAuth(),
          child: const MaterialApp(home: PlatformGovernanceScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Tenant Scope Active · Platform Governance'),
          findsOneWidget);
      expect(find.text('Greenwood Academy'), findsOneWidget);
    }, () {
      return MockClient((req) async {
        if (req.url.path.endsWith('/platform/organizations')) {
          return http.Response('{"detail":"Platform admin access required"}', 403);
        }
        if (req.url.path.endsWith('/plans')) {
          return http.Response(
            jsonEncode([
              {'id': 1, 'name': 'EduFlow Starter', 'currency': 'INR', 'monthly_price': 4999}
            ]),
            200,
          );
        }
        return http.Response('{}', 200);
      });
    });
  });

  testWidgets('PlatformGovernanceScreen renders Super Admin console when authorized',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await http.runWithClient(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => _TestAuth(),
          child: const MaterialApp(home: PlatformGovernanceScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(
          find.text('Tier 1 · Multi-Tenant Super Admin Console'), findsOneWidget);
      expect(find.text('Oakridge University'), findsOneWidget);
      expect(find.text('Suspend'), findsOneWidget);
    }, () {
      return MockClient((req) async {
        if (req.url.path.endsWith('/platform/organizations')) {
          return http.Response(
            jsonEncode({
              'total': 1,
              'items': [
                {
                  'id': 2,
                  'name': 'Oakridge University',
                  'slug': 'oakridge',
                  'institution_type': 'university',
                  'plan': 'Enterprise',
                  'subscription_status': 'active',
                  'is_active': true,
                  'user_counts': {'student': 420, 'teacher': 28},
                }
              ],
            }),
            200,
          );
        }
        return http.Response('[]', 200);
      });
    });
  });

  testWidgets('StaffOperationsScreen renders modules cleanly on mobile & switches tabs',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await http.runWithClient(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => _TestAuth(),
          child: const MaterialApp(home: StaffOperationsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Live Staff Check-In / Check-Out'), findsOneWidget);
      await tester.tap(find.text('Substitution Engine'));
      await tester.pumpAndSettle();
      expect(find.text('Automated Conflict-Free Substitute Matcher'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, () => MockClient((_) async => http.Response('[]', 200)));
  });

  testWidgets('StudentServicesScreen renders ID cards, analytics and certificates on desktop',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await http.runWithClient(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => _TestAuth(),
          child: const MaterialApp(home: StudentServicesScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('OFFICIAL STUDENT IDENTITY CARD'), findsOneWidget);
      await tester.tap(find.text('Reports & Analytics'));
      await tester.pumpAndSettle();
      expect(find.text('Wing Enrollment & Performance Distribution'), findsOneWidget);

      await tester.tap(find.text('Certifications'));
      await tester.pumpAndSettle();
      expect(find.text('Transfer Cert (TC)'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, () {
      return MockClient((req) async {
        if (req.url.path.endsWith('/students')) {
          return http.Response(
            jsonEncode([
              {
                'id': 1,
                'full_name': 'Aarav Sharma',
                'class_id': 1,
                'class_name': 'Grade 10 - A',
                'admission_number': 'ADM-1001',
                'roll_number': '10A-01',
                'status': 'active',
              }
            ]),
            200,
          );
        }
        if (req.url.path.endsWith('/classes')) {
          return http.Response(
            jsonEncode([
              {'id': 1, 'name': 'Grade 10', 'section': 'A', 'capacity': 40}
            ]),
            200,
          );
        }
        return http.Response('[]', 200);
      });
    });
  });

  testWidgets('TeachersScreen displays Cross-Wing Lecturer badges', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await http.runWithClient(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => _TestAuth(),
          child: const MaterialApp(home: TeachersScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('CROSS-WING FACULTY'), findsOneWidget);
      expect(find.text('Mathematics'), findsOneWidget);
    }, () {
      return MockClient((req) async {
        if (req.url.path.endsWith('/teachers')) {
          return http.Response(
            jsonEncode([
              {
                'id': 1,
                'user_id': 10,
                'full_name': 'Dr. Kavita Iyer',
                'email': 'kavita@greenwood.edu',
                'department_name': 'Mathematics',
                'designation': 'Senior Lecturer',
                'employee_code': 'EMP-010',
                'qualification': 'Ph.D',
              }
            ]),
            200,
          );
        }
        if (req.url.path.endsWith('/classes')) {
          return http.Response(
            jsonEncode([
              {'id': 1, 'name': 'Grade 5', 'section': 'A', 'capacity': 30},
              {'id': 2, 'name': 'Grade 8', 'section': 'B', 'capacity': 35},
            ]),
            200,
          );
        }
        if (req.url.path.endsWith('/timetable')) {
          return http.Response(
            jsonEncode([
              {
                'id': 1,
                'class_id': 1,
                'subject_id': 1,
                'subject_name': 'Math',
                'teacher_id': 10,
                'day_of_week': 0,
                'period_number': 1,
                'start_time': '09:00',
                'end_time': '09:45',
              },
              {
                'id': 2,
                'class_id': 2,
                'subject_id': 2,
                'subject_name': 'Math',
                'teacher_id': 10,
                'day_of_week': 1,
                'period_number': 2,
                'start_time': '10:00',
                'end_time': '10:45',
              },
            ]),
            200,
          );
        }
        return http.Response('[]', 200);
      });
    });
  });
}
