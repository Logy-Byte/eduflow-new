import 'package:eduflow_app/widgets/eduflow_spring_switch.dart';
import 'dart:convert';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/screens/settings_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/eduflow_form_sheet.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

class _Auth extends AuthProvider {
  @override
  bool get isAuthenticated => true;
  @override
  bool hasPermission(String permission) => true;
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
        boardAffiliation: 'CBSE',
      );
}

void main() {
  for (final width in [320.0, 390.0, 430.0, 1200.0]) {
    for (final dark in [false, true]) {
      testWidgets('Settings sections at ${width.toInt()}, dark=$dark, 1.3x',
          (tester) async {
        await tester.binding.setSurfaceSize(Size(width, 800));
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(() {
          tester.binding.setSurfaceSize(null);
          tester.platformDispatcher.clearTextScaleFactorTestValue();
        });
        final writes = <http.Request>[];
        final institution = <String, dynamic>{
          'attendance_mode': 'daily',
          'grading_scheme': 'letter',
          'fee_cycle': 'monthly',
          'academic_year_structure': 'two_term',
          'marks_visibility': 'after_publish',
        };
        await http.runWithClient(() async {
          await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
            create: (_) => _Auth(),
            child: MaterialApp(
              theme: dark ? AppConstants.darkTheme : AppConstants.lightTheme,
              home: const SettingsScreen(),
            ),
          ));
          await tester.pumpAndSettle();
          expect(find.text('Account'), findsOneWidget);
          expect(find.byType(TextField), findsOneWidget);
          expect(find.widgetWithText(TextField, 'Search settings'),
              findsOneWidget);

          Future<void> open(String title) async {
            final target = find.text(title).first;
            await tester.ensureVisible(target);
            await tester.pumpAndSettle();
            await tester.tap(target);
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull, reason: 'opening $title');
            expect(find.byType(EduFlowBackButton), findsOneWidget);
          }

          Future<void> back() async {
            await tester.tap(find.byType(EduFlowBackButton));
            await tester.pumpAndSettle();
            expect(find.text('Account'), findsOneWidget);
            expect(tester.takeException(), isNull);
          }

          await open('Institution Profile');
          expect(find.text('Greenwood Academy'), findsOneWidget);
          expect(find.byType(TextField), findsNothing);
          await back();

          await open('Institution preferences');
          expect(find.text('One mark per day'), findsOneWidget);
          expect(find.byType(DropdownButton<String>), findsNothing);
          await tester.tap(find.text('Edit'));
          await tester.pumpAndSettle();
          expect(find.byType(DropdownButton<String>), findsNWidgets(5));
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
          expect(find.byType(DropdownButton<String>), findsNothing);
          await back();

          await open('Email notifications');
          expect(find.byType(EduFlowSpringSwitchTile), findsNothing);
          await tester.tap(find.text('Edit'));
          await tester.pumpAndSettle();
          expect(
              tester
                  .widget<EduFlowSpringSwitchTile>(
                      find.byType(EduFlowSpringSwitchTile))
                  .onChanged,
              isNotNull);
          await back();

          await open('Online payments');
          expect(find.byType(TextField), findsNothing);
          expect(find.byType(EduFlowSpringSwitchTile), findsNothing);
          await tester.tap(find.text('Edit'));
          await tester.pumpAndSettle();
          expect(find.byType(TextField), findsNWidgets(2));
          expect(tester.takeException(), isNull);
          await back();

          await open('Academic setup');
          expect(find.text('2026-2027'), findsOneWidget);
          await back();

          await open('Organization console');
          expect(find.text('Supported Institutional Models'), findsOneWidget);
          await back();

          await open('Role-Based Access Control (RBAC)');
          expect(find.text('Principal'), findsOneWidget);
          await back();

          await open('Admission documents');
          expect(find.text('Transfer certificate'), findsOneWidget);
          await tester.ensureVisible(find.text('Add'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Add'));
          await tester.pumpAndSettle();
          expect(find.byType(EduFlowFormSheet), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Cancel'));
          await tester.pumpAndSettle();
          await back();

          await open('Domain & DNS');
          await back();
          await open('Appearance');
          expect(find.text('Dark mode'), findsOneWidget);
          await back();
          expect(writes, isEmpty);
          expect(tester.takeException(), isNull);
        },
            () => MockClient((req) async {
                  if (req.method != 'GET') writes.add(req);
                  final path = req.url.path;
                  final Object data;
                  if (path.endsWith('/institution-settings')) {
                    data = institution;
                  } else if (path.endsWith('/notification-matrix')) {
                    data = {
                      'actions': [
                        {
                          'key': 'attendance',
                          'label': 'Attendance email',
                          'template': 'attendance',
                          'template_configured': true,
                          'enabled': true
                        },
                      ]
                    };
                  } else if (path.endsWith('/payments/status')) {
                    data = {'enabled': false, 'keys_configured': false};
                  } else if (path.endsWith('/academic-years')) {
                    data = [
                      {
                        'id': 1,
                        'name': '2026-2027',
                        'start_date': '2026-04-01',
                        'end_date': '2027-03-31',
                        'is_current': true
                      }
                    ];
                  } else if (path.endsWith('/users/roles')) {
                    data = [
                      {
                        'name': 'Principal',
                        'description': 'School leader',
                        'permissions': ['settings.manage']
                      }
                    ];
                  } else if (path.endsWith('/admissions/requirements')) {
                    data = [
                      {'name': 'Transfer certificate', 'due_days': 7}
                    ];
                  } else {
                    data = [];
                  }
                  return http.Response(jsonEncode(data), 200,
                      headers: {'content-type': 'application/json'});
                }));
      });
    }
  }
}
