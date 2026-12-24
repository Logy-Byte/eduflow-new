import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eduflow_app/screens/staff_operations_screen.dart';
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
  setUp(() => SharedPreferences.setMockInitialValues({}));
  for (final width in [320.0, 390.0, 430.0, 1200.0]) {
    for (final dark in [false, true]) {
      testWidgets('staff modules and populated roster at $width dark=$dark',
          (tester) async {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await http.runWithClient(() async {
          await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
              create: (_) => _TestAuth(),
              child: MaterialApp(
                  theme: dark ? ThemeData.dark() : ThemeData.light(),
                  home: const StaffOperationsScreen())));
          await tester.pumpAndSettle();
          expect(find.text('Staff Operations'), findsOneWidget);
          final roster = find.text('Staff member 1');
          await tester.ensureVisible(roster);
          await tester.pumpAndSettle();
          expect(roster, findsOneWidget);
          expect(find.text('Staff member 11'), findsNothing);
          expect(tester.takeException(), isNull);
          final apply = find.text('Apply Leave');
          await tester.ensureVisible(apply);
          await tester.pumpAndSettle();
          await tester.tap(apply);
          await tester.pumpAndSettle();
          expect(find.text('Submit Leave Application'), findsOneWidget);
          final reason = find.widgetWithText(TextField, 'Reason');
          await tester.ensureVisible(reason);
          await tester.enterText(reason, 'Staff leave test');
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          tester.testTextInput.hide();
          await tester.pumpAndSettle();
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
          for (final name in [
            'Payroll & Salary',
            'Lesson Plans',
            'Substitution Engine',
            'Duties & Appraisals'
          ]) {
            final tab = find.text(name);
            await tester.ensureVisible(tab);
            await tester.pumpAndSettle();
            await tester.tap(tab);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
        },
            () => MockClient((request) async {
                  if (request.url.path
                      .endsWith('/staff-attendance/directory')) {
                    return http.Response(
                        jsonEncode(List.generate(
                            12,
                            (i) => {
                                  'id': 10 + i,
                                  'full_name': 'Staff member ${i + 1}',
                                  'staff_category':
                                      i.isEven ? 'support' : 'teaching',
                                  'role_name': i.isEven
                                      ? 'Support staff'
                                      : 'Faculty member',
                                })),
                        200);
                  }
                  return http.Response('[]', 200);
                }));
      });
    }
  }
}
