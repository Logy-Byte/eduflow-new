import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/screens/platform_governance_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';

class _TestAuth extends AuthProvider {
  final String role;
  final List<String> perms;

  _TestAuth({
    this.role = 'owner',
    this.perms = const [
      'teachers.view',
      'teachers.manage',
      'students.view',
      'students.manage',
      'subjects.manage',
      'notices.manage',
      'settings.manage',
    ],
  });

  @override
  bool get isAuthenticated => true;

  @override
  UserProfile? get user => UserProfile(
        id: 1,
        email: '$role@greenwood.edu',
        fullName: role == 'student' ? 'Aarav Sharma' : 'Principal Maya',
        userType: role,
        roleKey: role,
        roleName: role,
        permissions: perms,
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
  bool hasPermission(String perm) => perms.contains(perm);
}

void main() {
  for (final width in [320.0, 390.0, 430.0, 1200.0]) {
    for (final dark in [false, true]) {
      testWidgets(
          'governance $width dark=$dark: overview, details, onboarding and permission catalog',
          (tester) async {
        tester.view.physicalSize = Size(width, 820);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final writes = <http.Request>[];
        await http.runWithClient(() async {
          await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
            create: (_) => _TestAuth(role: 'super_admin'),
            child: MaterialApp(
              theme: dark ? ThemeData.dark() : ThemeData.light(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: const TextScaler.linear(1.2)),
                child: child!,
              ),
              home: const PlatformGovernanceScreen(),
            ),
          ));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('Platform Governance'), findsOneWidget);
          final title = find.text('Institution 1').first;
          await tester.ensureVisible(title);
          await tester.tap(title);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          if (width < 1024) {
            expect(find.text('Institution details'), findsOneWidget);
            expect(find.textContaining('tenant-1.'), findsOneWidget);
            await tester.tap(find.byTooltip('Back'));
            await tester.pumpAndSettle();
          }
          final menu = find.byTooltip('Institution actions').first;
          await tester.ensureVisible(menu);
          await tester.tap(menu);
          await tester.pumpAndSettle();
          expect(find.text('Suspend'), findsOneWidget);
          expect(find.text('Resend Invite'), findsOneWidget);
          Navigator.of(tester.element(find.text('Suspend'))).pop();
          await tester.pumpAndSettle();
          final perms = find.text('Students & Admissions');
          await tester.ensureVisible(perms);
          await tester.tap(perms);
          await tester.pumpAndSettle();
          expect(find.text('View students'), findsOneWidget);
          expect(find.text('students.view · Granted to your account'),
              findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.byType(FloatingActionButton));
          await tester.pumpAndSettle();
          expect(find.text('Onboard New Tenant Institution'), findsOneWidget);
          expect(find.text('Institution Name *'), findsOneWidget);
          await tester.ensureVisible(find.text('Invite Valid (hrs)'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.ensureVisible(find.text('Cancel'));
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
          expect(writes, isEmpty);
          expect(tester.takeException(), isNull);
        },
            () => MockClient((req) async {
                  if (req.method != 'GET') writes.add(req);
                  if (req.url.path.endsWith('/platform/organizations')) {
                    return http.Response(
                        jsonEncode({
                          'items': [
                            for (var i = 1; i <= 12; i++)
                              {
                                'id': i,
                                'name': 'Institution $i',
                                'slug': 'tenant-$i',
                                'institution_type': 'university',
                                'plan': 'Enterprise',
                                'subscription_status': 'active',
                                'is_active': true,
                                'user_counts': {'student': 420, 'teacher': 28},
                              }
                          ]
                        }),
                        200);
                  }
                  if (req.url.path.endsWith('/plans'))
                    return http.Response(
                        jsonEncode([
                          {
                            'id': 1,
                            'name': 'Enterprise subscription long plan',
                            'currency': 'INR',
                            'monthly_price': 2500
                          }
                        ]),
                        200);
                  if (req.url.path.endsWith('/users/permissions/catalog'))
                    return http.Response(
                        jsonEncode({
                          'groups': [
                            {
                              'label': 'Students & Admissions',
                              'permissions': [
                                {
                                  'label': 'View students',
                                  'key': 'students.view'
                                }
                              ]
                            }
                          ]
                        }),
                        200);
                  return http.Response('{}', 200);
                }));
      });
    }
  }
}
