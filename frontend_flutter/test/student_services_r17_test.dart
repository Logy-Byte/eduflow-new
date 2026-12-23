import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/screens/student_services_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/eduflow_ui_components.dart';

class _Auth extends AuthProvider {
  @override
  bool get isAuthenticated => true;
  @override
  UserProfile? get user => UserProfile(
      id: 1,
      email: 'test@example.test',
      fullName: 'Example Owner',
      userType: 'owner',
      roleKey: 'owner',
      roleName: 'Owner',
      permissions: const ['students.manage', 'certificates.manage']);
  @override
  OrgProfile? get org => OrgProfile(
      id: 1,
      name: 'Example Academy',
      slug: 'example',
      institutionType: 'k12_school',
      currency: 'INR',
      timezone: 'Asia/Kolkata',
      subscriptionStatus: 'active',
      planName: 'Academy');
  @override
  bool hasPermission(String perm) =>
      ['students.manage', 'certificates.manage'].contains(perm);
}

dynamic _fixture(String path) {
  if (path.endsWith('/students'))
    return [
      {
        'id': 1,
        'full_name': 'Aarav Example Long Name',
        'class_name': 'Grade 8 A',
        'admission_number': 'EX-2026-000000001',
        'phone': '9999999999',
        'blood_group': 'O+'
      }
    ];
  if (path.endsWith('/classes'))
    return [
      {'id': 1, 'name': 'Grade 8 A'}
    ];
  if (path.endsWith('/exams'))
    return [
      {'id': 1, 'name': 'End of term assessment'}
    ];
  if (path.endsWith('/grades'))
    return [
      {
        'student_id': 1,
        'subject_name': 'Mathematics',
        'marks_obtained': 95,
        'grade_letter': 'A'
      }
    ];
  if (path.endsWith('/certificates'))
    return [
      {
        'id': 1,
        'recipient_name': 'Aarav Example Long Name',
        'certificate_type': 'transfer_certificate',
        'certificate_number': 'EX-CERT-2026-00000000001',
        'verification_code': 'VERIFY-000000000001',
        'status': 'valid'
      }
    ];
  if (path.endsWith('/attendance/summary'))
    return {'attendance_rate_percent': 97.2};
  return [];
}

void main() {
  for (final width in [320.0, 390.0, 430.0, 1200.0]) {
    for (final dark in [false, true]) {
      testWidgets('All service modules at ${width.toInt()}, dark=$dark',
          (tester) async {
        tester.view.physicalSize = Size(width, 860);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await http.runWithClient(() async {
          await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
            create: (_) => _Auth(),
            child: MaterialApp(
              theme: dark ? ThemeData.dark() : ThemeData.light(),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(1.3)),
                child: child!,
              ),
              home: const StudentServicesScreen(),
            ),
          ));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final moduleTabs = find.byType(EduFlowFilterTabs<int>);
          for (final module in [
            'Reports & Analytics',
            'Certifications',
            'Sports & Athletics',
            'Clubs & Awards'
          ]) {
            final tile =
                find.descendant(of: moduleTabs, matching: find.text(module));
            await tester.ensureVisible(tile);
            await tester.tap(tile);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: module);
          }
          expect(find.text('Enroll'), findsOneWidget);
          await tester.ensureVisible(find.text('Enroll'));
          await tester.tap(find.text('Enroll'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('Cancel'), findsOneWidget);
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
        },
            () => MockClient((request) async {
                  return http.Response(
                      jsonEncode(_fixture(request.url.path)), 200);
                }));
      });
    }
  }
}
