import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/screens/platform_governance_screen.dart';
import 'package:eduflow_app/screens/staff_operations_screen.dart';
import 'package:eduflow_app/screens/student_services_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/screens/settings_screen.dart';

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
  final cases = <String, Widget>{
    'staff': const StaffOperationsScreen(),
    'students': const StudentServicesScreen(),
    'governance': const PlatformGovernanceScreen(),
    'settings': const SettingsScreen(),
  };
  for (final dark in [false, true]) {
    for (final entry in cases.entries) {
      testWidgets('${entry.key} loads at 320px ${dark ? 'dark' : 'light'}',
          (tester) async {
        tester.view.physicalSize = const Size(320, 820);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await http.runWithClient(() async {
          await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
              create: (_) => _TestAuth(
                  role: entry.key == 'governance' ? 'super_admin' : 'owner'),
              child: MaterialApp(
                  theme: dark ? ThemeData.dark() : ThemeData.light(),
                  home: entry.value)));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          if (entry.key == 'staff')
            expect(find.text('Staff Operations'), findsOneWidget);
          if (entry.key == 'students')
            expect(find.text('Student Services & Credentials'), findsOneWidget);
        },
            () => MockClient((request) async {
                  if (request.url.path.endsWith('/platform/organizations'))
                    return http.Response(
                        jsonEncode({'total': 0, 'items': []}), 200);
                  if (request.url.path.endsWith('/users/permissions/catalog'))
                    return http.Response(
                        jsonEncode({'groups': [], 'all_keys': []}), 200);
                  return http.Response('[]', 200);
                }));
      });
    }
  }
}
