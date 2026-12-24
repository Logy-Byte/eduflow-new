import 'package:eduflow_app/widgets/student_form_controls.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/core/hierarchy_adapter.dart';
import 'package:eduflow_app/core/tier_theme.dart';
import 'package:eduflow_app/screens/attendance_screen.dart';
import 'package:eduflow_app/screens/communications_screen.dart';
import 'package:eduflow_app/screens/exams_screen.dart';
import 'package:eduflow_app/screens/platform_governance_screen.dart';
import 'package:eduflow_app/screens/staff_operations_screen.dart';
import 'package:eduflow_app/screens/student_services_screen.dart';
import 'package:eduflow_app/screens/teachers_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/tier_architecture_widgets.dart';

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
      'certificates.manage',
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
  testWidgets(
      'TierArchitectureBanner opens Live Architecture Explorer & dispatches taps',
      (tester) async {
    TierLevel? tapped;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TierArchitectureBanner(
            activeTier: TierLevel.organization,
            institutionType: 'k12_school',
            organizationName: 'Greenwood Academy',
            classCount: 12,
            facultyCount: 8,
            studentCount: 180,
            crossWingCount: 3,
            onTierSelected: (t) => tapped = t,
          ),
        ),
      ),
    );

    expect(find.text('8-TIER ARCHITECTURE'), findsOneWidget);
    expect(find.text('School Groups / Chains'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('explore-8-tiers-btn')));
    await tester.pumpAndSettle();
    expect(find.text('8-Tier Live Architecture Explorer'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    final pill7 = find.byKey(const ValueKey('tier-pill-7'));
    await tester.ensureVisible(pill7);
    await tester.pumpAndSettle();
    await tester.tap(pill7);
    expect(tapped, TierLevel.staffOps);
  });

  testWidgets('LivePeriodAlertBanner renders active session alert clearly',
      (tester) async {
    const alert = PeriodAlertStatus(
      slot: {'id': 1, 'period_number': 2},
      isLiveNow: true,
      minutesDelta: 25,
      headline: 'LIVE NOW · Period 2',
      detail: 'Mathematics (09:00–09:45) · 25m remaining · Room 102',
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: LivePeriodAlertBanner(alert: alert)),
      ),
    );
    expect(find.text('LIVE NOW · Period 2'), findsOneWidget);
    expect(find.textContaining('Mathematics'), findsOneWidget);
  });

  testWidgets(
      'PlatformGovernanceScreen degrades gracefully on 403 tenant scope',
      (tester) async {
    await http.runWithClient(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => _TestAuth(),
          child: const MaterialApp(home: PlatformGovernanceScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Active Institution Boundary'), findsOneWidget);
      expect(find.text('Greenwood Academy'), findsOneWidget);
    }, () {
      return MockClient((req) async {
        if (req.url.path.endsWith('/platform/organizations')) {
          return http.Response(
              '{"detail":"Platform admin access required"}', 403);
        }
        if (req.url.path.endsWith('/plans')) {
          return http.Response(
            jsonEncode([
              {
                'id': 1,
                'name': 'EduFlow Starter',
                'currency': 'INR',
                'monthly_price': 4999
              }
            ]),
            200,
          );
        }
        return http.Response('{}', 200);
      });
    });
  });

  testWidgets(
      'PlatformGovernanceScreen renders Super Admin 2-pane console & RBAC matrix',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => _TestAuth(),
          child: const MaterialApp(home: PlatformGovernanceScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Platform Governance'), findsOneWidget);
      expect(find.text('Global Tenant Portfolio Mix'), findsOneWidget);
      expect(find.text('Oakridge University'), findsWidgets);
      expect(
          find.text('Tenant Telemetry & Governance Inspector'), findsOneWidget);
      expect(find.text('Platform RBAC Permission Matrix (1 Modules)'),
          findsOneWidget);
      final menu = find.byTooltip('Institution actions').first;
      await tester.ensureVisible(menu);
      await tester.tap(menu);
      await tester.pumpAndSettle();
      expect(find.text('Suspend'), findsOneWidget);
      expect(find.text('Resend Invite'), findsOneWidget);
      Navigator.of(tester.element(find.text('Suspend'))).pop();
      await tester.pumpAndSettle();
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
        if (req.url.path.endsWith('/users/permissions/catalog')) {
          return http.Response(
            jsonEncode({
              'groups': [
                {
                  'module': 'students',
                  'label': 'Students & Admissions',
                  'permissions': [
                    {'key': 'students.view', 'label': 'View students'},
                    {'key': 'students.manage', 'label': 'Manage admissions'},
                  ],
                }
              ],
              'all_keys': ['students.view', 'students.manage'],
            }),
            200,
          );
        }
        return http.Response('[]', 200);
      });
    });
  });

  testWidgets(
      'StaffOperationsScreen renders biometric mobile view & desktop master-detail payroll',
      (tester) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await http.runWithClient(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => _TestAuth(),
          child: const MaterialApp(
            home: StaffOperationsScreen(key: ValueKey('mobile-staff-ops')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Biometric & App Check-In Terminal'), findsOneWidget);
      expect(find.text('Sync Biometric'), findsOneWidget);

      final subTab = find.text('Substitution Engine');
      await tester.ensureVisible(subTab);
      await tester.pumpAndSettle();
      await tester.tap(subTab);
      await tester.pumpAndSettle();
      expect(find.text('Automated Conflict-Free Substitute Matcher'),
          findsOneWidget);
      expect(tester.takeException(), isNull);
    }, () => MockClient((_) async => http.Response('[]', 200)));

    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    await http.runWithClient(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => _TestAuth(),
          child: const MaterialApp(
            home: StaffOperationsScreen(key: ValueKey('desktop-payroll')),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Payroll & Salary'));
      await tester.pumpAndSettle();
      expect(find.text('Itemized Monthly Pay Slip'), findsOneWidget);
      expect(find.text('TDS (Income Tax)'), findsOneWidget);
      expect(find.text('Provident Fund (PF)'), findsOneWidget);
      expect(find.text('Professional Tax'), findsOneWidget);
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
                'specialization': 'Algebra',
                'employment_type': 'permanent',
                'max_weekly_hours': 24.0,
                'hourly_rate': 0.0,
              }
            ]),
            200,
          );
        }
        return http.Response('[]', 200);
      });
    });
  });

  testWidgets(
      'StudentServicesScreen renders master-detail KYC, ID cards, transcripts and certificates on desktop',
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

      expect(find.text('OFFICIAL STUDENT IDENTITY CARD'), findsNothing);
      await tester.tap(find.text('Aarav Sharma'));
      await tester.pumpAndSettle();
      expect(find.text('OFFICIAL STUDENT IDENTITY CARD'), findsOneWidget);
      expect(
          find.text('Document Verification & KYC Checklist'), findsOneWidget);

      await tester.tap(find.text('Reports & Analytics'));
      await tester.pumpAndSettle();
      expect(find.text('Wing Enrollment & Performance Distribution'),
          findsOneWidget);
      expect(find.text('Academic Transcript Studio'), findsOneWidget);

      await tester.tap(find.text('Certifications'));
      await tester.pumpAndSettle();
      expect(find.text('Transfer Cert (TC)'), findsNothing);
      await tester.tap(find.text('Issue credential'));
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
        if (req.url.path.endsWith('/exams')) {
          return http.Response(
            jsonEncode([
              {
                'id': 5,
                'name': 'Midterm 2026',
                'exam_type': 'term',
                'start_date': '2026-10-01',
                'end_date': '2026-10-10',
                'is_published': true,
              }
            ]),
            200,
          );
        }
        if (req.url.path.endsWith('/exams/5/grades')) {
          return http.Response(
            jsonEncode([
              {
                'id': 1,
                'exam_schedule_id': 1,
                'subject_name': 'Mathematics',
                'student_id': 1,
                'student_name': 'Aarav Sharma',
                'marks_obtained': 92,
                'grade_letter': 'A+',
              }
            ]),
            200,
          );
        }
        return http.Response('[]', 200);
      });
    });
  });

  testWidgets('TeachersScreen compact cross-wing row opens full assignments',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const teacher = {
      'id': 1,
      'user_id': 10,
      'full_name': 'Dr. Kavita Iyer',
      'email': 'kavita@greenwood.edu',
      'department_name': 'Mathematics',
      'designation': 'Senior Lecturer',
      'employee_code': 'EMP-010',
      'qualification': 'Ph.D',
    };
    const classes = [
      {'id': 1, 'name': 'Grade 5', 'section': 'A', 'capacity': 30},
      {'id': 2, 'name': 'Grade 8', 'section': 'B', 'capacity': 35},
    ];
    const timetable = [
      {
        'id': 1,
        'class_id': 1,
        'class_name': 'Grade 5',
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
        'class_name': 'Grade 8',
        'subject_id': 2,
        'subject_name': 'Math',
        'teacher_id': 10,
        'day_of_week': 1,
        'period_number': 2,
        'start_time': '10:00',
        'end_time': '10:45',
      },
    ];
    await http.runWithClient(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => _TestAuth(),
          child: const MaterialApp(home: TeachersScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('CROSS-WING'), findsOneWidget);
      expect(find.text('Dr. Kavita Iyer'), findsOneWidget);
      expect(
          find.textContaining('Senior Lecturer · Mathematics'), findsOneWidget);
      // The compact directory no longer duplicates qualification or class chips.
      expect(find.text('Ph.D'), findsNothing);
      expect(find.text('Grade 5 · A'), findsNothing);
      await tester.tap(find.text('Dr. Kavita Iyer'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('faculty-avatar')), findsOneWidget);
      await tester.ensureVisible(find.text('Classes & Subjects'));
      await tester.tap(find.text('Classes & Subjects'));
      await tester.pumpAndSettle();
      expect(find.text('Grade 5 · A'), findsOneWidget);
      expect(find.text('Grade 8 · B'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, () {
      return MockClient((req) async {
        final path = req.url.path;
        final Object response;
        if (path.endsWith('/teachers/1/overview')) {
          response = {
            'teacher': teacher,
            'assigned_classes': classes,
            'assigned_subjects': const [],
            'timetable': timetable,
          };
        } else if (path.endsWith('/teachers')) {
          response = [teacher];
        } else if (path.endsWith('/classes')) {
          response = classes;
        } else if (path.endsWith('/timetable')) {
          response = timetable;
        } else {
          response = const [];
        }
        return http.Response(jsonEncode(response), 200);
      });
    });
  });

  testWidgets(
      'ExamsScreen opens read-only student Report Card detail and full page',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await http.runWithClient(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => _TestAuth(role: 'student', perms: const []),
          child: const MaterialApp(home: ExamsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Exam actions'), findsNothing);
      await tester.tap(find.text('Midterm 2026'));
      await tester.pumpAndSettle();
      expect(find.text('Examination details'), findsOneWidget);
      expect(find.text('Schedule & marks'), findsNothing);
      expect(find.text('Publish results'), findsNothing);
      expect(find.text('Report card'), findsOneWidget);
      await tester.tap(find.text('Report card'));
      await tester.pumpAndSettle();
      expect(find.text('Subjects: 2'), findsOneWidget);
      expect(find.text('Avg: 88.0 (A)'), findsOneWidget);
    }, () {
      return MockClient((req) async {
        if (req.url.path.endsWith('/exams')) {
          return http.Response(
            jsonEncode([
              {
                'id': 5,
                'name': 'Midterm 2026',
                'exam_type': 'term',
                'start_date': '2026-10-01',
                'end_date': '2026-10-10',
                'is_published': true,
              }
            ]),
            200,
          );
        }
        if (req.url.path.endsWith('/exams/5/grades')) {
          return http.Response(
            jsonEncode([
              {
                'id': 1,
                'exam_schedule_id': 1,
                'subject_name': 'Mathematics',
                'student_id': 1,
                'marks_obtained': 92,
                'grade_letter': 'A+',
              },
              {
                'id': 2,
                'exam_schedule_id': 2,
                'subject_name': 'Physics',
                'student_id': 1,
                'marks_obtained': 84,
                'grade_letter': 'A',
              },
            ]),
            200,
          );
        }
        return http.Response('[]', 200);
      });
    });
  });

  testWidgets(
      'CommunicationsScreen renders categories, sends categorized email/SMS, and displays logs',
      (tester) async {
    tester.view.physicalSize = const Size(1024, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var emailDispatched = false;
    await http.runWithClient(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => _TestAuth(
            perms: const [
              'communications.view',
              'communications.send',
            ],
          ),
          child: const MaterialApp(home: CommunicationsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Delivery Logs'), findsOneWidget);
      expect(find.text('Send via EMAIL'), findsNothing);
      await tester.tap(find.text('New message'));
      await tester.pumpAndSettle();
      expect(find.text('Message channel'), findsOneWidget);
      final send = find.widgetWithText(FilledButton, 'Send via EMAIL');
      expect(tester.widget<FilledButton>(send).onPressed, isNull);
      final subject = find.byWidgetPredicate((w) =>
          w is TextField &&
          w.decoration?.label is StudentFormLabel &&
          (w.decoration!.label as StudentFormLabel).text ==
              'Email Subject / Title');
      await tester.ensureVisible(subject);
      await tester.enterText(subject, 'Sample fee reminder');
      final message = find.byKey(const ValueKey('communication-message-input'));
      await tester.ensureVisible(message);
      await tester.enterText(
          message, 'Synthetic notice with no real recipient');
      await tester.pumpAndSettle();
      await tester.ensureVisible(send);
      await tester.tap(send);
      await tester.pumpAndSettle();
      expect(emailDispatched, isFalse);
      expect(find.text('Review recipients'), findsOneWidget);
      await tester.tap(find.text('Send now'));
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(emailDispatched, isTrue);

      expect(find.text('Delivery Logs'), findsOneWidget);
      expect(find.text('parent@school.edu'), findsOneWidget);
      expect(find.textContaining('Email · Fees & Receipts'), findsOneWidget);
    }, () {
      return MockClient((req) async {
        if (req.url.path.endsWith('/communications/categories')) {
          return http.Response(
            jsonEncode({
              'categories': {
                'general': {'label': 'General Notices'},
                'fees': {'label': 'Fees & Receipts'},
              },
            }),
            200,
          );
        }
        if (req.url.path.endsWith('/communications/email/send')) {
          emailDispatched = true;
          return http.Response(jsonEncode({'total': 1, 'results': []}), 200);
        }
        if (req.url.path.endsWith('/communications/logs')) {
          return http.Response(
            jsonEncode([
              {
                'id': 1,
                'channel': 'email',
                'category': 'fees',
                'recipient_target': 'parent@school.edu',
                'message_preview': 'Fee due tomorrow',
                'status': 'sent',
              }
            ]),
            200,
          );
        }
        return http.Response('[]', 200);
      });
    });
  });

  testWidgets(
      'AttendanceScreen displays student leave requests and triggers approve',
      (tester) async {
    tester.view.physicalSize = const Size(1024, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var approvedCalled = false;
    await http.runWithClient(() async {
      await tester.pumpWidget(
        ChangeNotifierProvider<AuthProvider>(
          create: (_) => _TestAuth(
            perms: const [
              'attendance.view',
              'attendance.mark',
              'leaves.approve_student',
              'leaves.manage',
            ],
          ),
          child: const MaterialApp(home: AttendanceScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Student leave requests'), findsOneWidget);
      expect(find.textContaining('Aarav Sharma'), findsOneWidget);

      final leave = find.text('Aarav Sharma');
      await tester.ensureVisible(leave);
      await tester.pumpAndSettle();
      await tester.tap(leave);
      await tester.pumpAndSettle();
      expect(find.text('Leave request'), findsOneWidget);
      final approveBtn = find.text('Approve');
      await tester.ensureVisible(approveBtn);
      await tester.pumpAndSettle();
      await tester.tap(approveBtn);
      await tester.pump(const Duration(seconds: 4));
      await tester.pumpAndSettle();
      expect(approvedCalled, isTrue);
    }, () {
      return MockClient((req) async {
        if (req.url.path.endsWith('/leaves/requests')) {
          return http.Response(
            jsonEncode([
              {
                'id': 77,
                'applicant_name': 'Aarav Sharma',
                'applicant_type': 'student',
                'leave_type': 'ML',
                'start_date': '2026-12-20',
                'end_date': '2026-12-21',
                'total_days': 2,
                'current_step': 1,
                'required_steps': 2,
                'reason': 'Fever recovery',
                'status': 'pending',
              }
            ]),
            200,
          );
        }
        if (req.url.path.endsWith('/leaves/requests/77/action')) {
          expect(req.method, 'POST');
          expect(jsonDecode(req.body)['action'], 'approve');
          approvedCalled = true;
          return http.Response(
              jsonEncode({'id': 77, 'status': 'approved'}), 200);
        }
        return http.Response('[]', 200);
      });
    });
  });
}
