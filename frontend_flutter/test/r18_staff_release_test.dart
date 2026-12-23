import 'dart:convert';

import 'package:eduflow_app/screens/staff_operations_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_toast.dart';
import 'package:eduflow_app/widgets/eduflow_ui_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _ReleaseAuth extends AuthProvider {
  @override
  bool get isAuthenticated => true;
  @override
  UserProfile? get user => UserProfile(
        id: 883,
        email: 'staff@example.test',
        fullName: 'Staff QA',
        userType: 'staff',
        roleKey: 'owner',
        roleName: 'Owner',
        campusId: 1,
        permissions: const ['payroll.manage', 'payroll.approve'],
      );
  @override
  OrgProfile? get org => OrgProfile(
        id: 881,
        name: 'Stress Test Academy',
        slug: 'stress-test',
        institutionType: 'k12_school',
        currency: 'INR',
        timezone: 'Asia/Kolkata',
        subscriptionStatus: 'active',
        planName: 'Test',
      );
  @override
  bool hasPermission(String permission) =>
      user!.permissions.contains(permission);
}

Future<void> _mount(WidgetTester t, double width) async {
  t.view.physicalSize = Size(width, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
    create: (_) => _ReleaseAuth(),
    child: const MaterialApp(home: StaffOperationsScreen()),
  ));
  await t.pumpAndSettle();
}

Future<void> _finish(WidgetTester t) async {
  EduFlowToast.dismiss(immediate: true);
  await t.pumpWidget(const SizedBox.shrink());
  await t.pumpAndSettle();
}

Finder _section(String id) => find.byKey(ValueKey('staff-paged-$id'));
Finder _within(Finder root, Finder child) =>
    find.descendant(of: root, matching: child);

Future<void> _jump(WidgetTester t, Finder section, String page) async {
  final button =
      _within(section, find.byKey(const ValueKey('pagination-open-jump')));
  await t.ensureVisible(button);
  await t.pumpAndSettle();
  await t.tap(button);
  await t.pumpAndSettle();
  await t.enterText(find.byKey(const ValueKey('pagination-page-input')), page);
  await t.pumpAndSettle();
  await t.tap(find.text('Go'));
  await t.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('1014 payslips and 169 salaries stay bounded; last actions work',
      (t) async {
    final payslips = List.generate(
        1014,
        (i) => <String, dynamic>{
              'id': 10001 + i,
              'staff_name': 'Payroll record ${i + 1}',
              'month': '2026-12',
              'staff_category': 'teaching',
              'net_salary': 1000,
              'status': 'draft',
              'present_days': 20,
              'working_days': 22,
              'unpaid_leave_days': 0,
              'leave_deduction': 0,
            });
    final structures = List.generate(
        169,
        (i) => <String, dynamic>{
              'user_id': 20001 + i,
              'staff_name': 'Salary ${i + 1}',
              'designation': 'Teacher',
              'net_monthly': 1000,
            });
    final roster = List.generate(
        169,
        (i) => <String, dynamic>{
              'id': 20001 + i,
              'full_name': 'Teacher ${i + 1}',
              'staff_category': 'teaching',
              'role_name': 'Teacher',
            });
    final approved = <String>[];
    await http.runWithClient(() async {
      await _mount(t, 320);
      final payroll = find.text('Payroll & Salary');
      await t.ensureVisible(payroll);
      await t.pumpAndSettle();
      await t.tap(payroll);
      await t.pumpAndSettle();
      final pay = _section('payslips');
      final salary = _section('salary');
      expect(find.text('Generated Payslips (1014)'), findsOneWidget);
      expect(find.text('Configured Salary Structures (169)'), findsOneWidget);
      expect(_within(pay, find.byType(EduFlowCard)), findsNWidgets(10));
      expect(_within(salary, find.byType(EduFlowCard)), findsNWidgets(10));
      expect(find.textContaining('Payroll record 11 ·'), findsNothing);
      expect(find.textContaining('Salary 11 ('), findsNothing);

      await _jump(t, pay, '102');
      expect(_within(pay, find.byType(EduFlowCard)), findsNWidgets(4));
      expect(_within(pay, find.text('1011–1014 of 1014')), findsOneWidget);
      final last = find.textContaining('Payroll record 1014 ·');
      expect(last, findsOneWidget);
      final approve = _within(
          find.ancestor(of: last, matching: find.byType(EduFlowCard)),
          find.text('Approve'));
      await t.ensureVisible(approve);
      await t.pumpAndSettle();
      await t.tap(approve);
      await t.pumpAndSettle();
      expect(approved, ['/payroll/payslips/11014/approve']);
      expect(find.textContaining('Payroll record 1014 ·'), findsOneWidget);
      EduFlowToast.dismiss(immediate: true);
      await t.pumpAndSettle();

      await _jump(t, salary, '17');
      expect(_within(salary, find.byType(EduFlowCard)), findsNWidgets(9));
      expect(_within(salary, find.text('161–169 of 169')), findsOneWidget);
      final lastSalary = find.textContaining('Salary 169 (');
      final edit = _within(
          find.ancestor(of: lastSalary, matching: find.byType(EduFlowCard)),
          find.text('Edit'));
      await t.ensureVisible(edit);
      await t.pumpAndSettle();
      await t.tap(edit);
      await t.pumpAndSettle();
      expect(find.text('Configure Staff Salary Structure'), findsOneWidget);
      expect(find.byType(EduFlowSearchSelect<int>), findsOneWidget);
      await t.tap(find.byType(EduFlowSearchSelect<int>));
      await t.pumpAndSettle();
      final search = find.widgetWithText(TextField, 'Search options');
      await t.enterText(search, 'Teacher 167');
      await t.pumpAndSettle();
      await t.tap(find.text('Teacher 167 (teaching)').last);
      await t.pumpAndSettle();
      expect(find.text('Teacher 167 (teaching)'), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      await _finish(t);
    },
        () => MockClient((r) async {
              if (r.url.path.endsWith('/staff-attendance/directory'))
                return http.Response(jsonEncode(roster), 200);
              if (r.url.path.endsWith('/payroll/payslips'))
                return http.Response(jsonEncode(payslips), 200);
              if (r.url.path.endsWith('/payroll/structures'))
                return http.Response(jsonEncode(structures), 200);
              if (r.url.path.endsWith('/payroll/payslips/11014/approve')) {
                approved.add('/payroll/payslips/11014/approve');
                payslips.last['status'] = 'approved';
                return http.Response('{}', 200);
              }
              return http.Response('[]', 200);
            }));
  });

  testWidgets('rejected leave remains on form with exact input; retry confirms',
      (t) async {
    final bodies = <dynamic>[];
    var deny = true;
    await http.runWithClient(() async {
      await _mount(t, 390);
      await t.ensureVisible(find.text('Apply Leave'));
      await t.pumpAndSettle();
      await t.tap(find.text('Apply Leave'));
      await t.pumpAndSettle();
      final reason = find.widgetWithText(TextField, 'Reason');
      await t.ensureVisible(reason);
      await t.enterText(reason, 'QA reason retained');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      final submit = find.widgetWithText(FilledButton, 'Submit');
      await t.ensureVisible(submit);
      final handler = t.widget<FilledButton>(submit).onPressed!;
      handler();
      handler();
      await t.pumpAndSettle();
      expect(bodies.length, 1);
      expect(bodies.first['reason'], 'QA reason retained');
      expect(find.text('Submit Leave Application'), findsOneWidget);
      expect(
          t.widget<TextField>(reason).controller!.text, 'QA reason retained');
      expect(find.text('Leave request was not submitted. Leave denied'),
          findsOneWidget);
      expect(find.text('Leave request submitted.'), findsNothing);
      deny = false;
      await t.tap(submit);
      await t.pumpAndSettle();
      expect(bodies.length, 2);
      expect(bodies.last, bodies.first);
      expect(find.text('Submit Leave Application'), findsNothing);
      expect(find.text('Leave request submitted.'), findsOneWidget);
      expect(t.takeException(), isNull);
      await _finish(t);
    },
        () => MockClient((r) async {
              if (r.method == 'POST' &&
                  r.url.path.endsWith('/leaves/requests')) {
                bodies.add(jsonDecode(r.body));
                return deny
                    ? http.Response('{"detail":"Leave denied"}', 403)
                    : http.Response('{}', 200);
              }
              return http.Response('[]', 200);
            }));
  });
}
