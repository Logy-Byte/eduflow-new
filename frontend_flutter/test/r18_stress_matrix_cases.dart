import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/state/hierarchy_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:eduflow_app/screens/dashboard_screen.dart';
import 'package:eduflow_app/screens/students_screen.dart';
import 'package:eduflow_app/screens/teachers_screen.dart';
import 'package:eduflow_app/screens/classes_screen.dart';
import 'package:eduflow_app/screens/timetable_screen.dart';
import 'package:eduflow_app/screens/attendance_screen.dart';
import 'package:eduflow_app/screens/assignments_screen.dart';
import 'package:eduflow_app/screens/exams_screen.dart';
import 'package:eduflow_app/screens/fees_screen.dart';
import 'package:eduflow_app/screens/library_screen.dart';
import 'package:eduflow_app/screens/notices_screen.dart';
import 'package:eduflow_app/screens/chat_screen.dart';
import 'package:eduflow_app/screens/settings_screen.dart';
import 'package:eduflow_app/screens/staff_operations_screen.dart';
import 'package:eduflow_app/screens/student_services_screen.dart';
import 'package:eduflow_app/screens/platform_governance_screen.dart';
import 'package:eduflow_app/screens/communications_screen.dart';
import 'package:eduflow_app/screens/promotions_screen.dart';
import 'package:eduflow_app/screens/holidays_events_screen.dart';
import 'package:eduflow_app/screens/inter_school_events_screen.dart';
import 'package:eduflow_app/screens/notification_policy_screen.dart';
import 'package:eduflow_app/screens/missing_documents_screen.dart';
import 'package:eduflow_app/screens/student_detail_screen.dart';
import 'package:eduflow_app/screens/teacher_detail_screen.dart';
import 'package:eduflow_app/screens/class_detail_screen.dart';
import '../tool/design_preview.dart'
    show
        previewStressFixtureResponse,
        previewStressHierarchyProvider,
        previewStressReset,
        previewStressUseRole;

class _Owner extends AuthProvider {
  _Owner({this.platform = false});
  final bool platform;
  @override
  bool get isAuthenticated => true;
  @override
  UserProfile? get user => UserProfile(
      id: 1,
      email: 'preview@example.invalid',
      fullName: 'Alex Morgan',
      userType: 'staff',
      roleKey: platform ? 'super_admin' : 'owner',
      roleName: 'Principal',
      permissions: []);
  @override
  OrgProfile? get org => OrgProfile(
      id: 1,
      name: 'Northfield Academy',
      slug: 'design-preview',
      institutionType: 'k12_school',
      currency: 'INR',
      timezone: 'Asia/Kolkata',
      subscriptionStatus: 'trial',
      planName: 'Preview');
  @override
  bool hasPermission(String _) => true;
}

void matrixAt(double width) {
  final routes = <String, Widget>{
    'Dashboard': DashboardScreen(onNavigate: (_) {}),
    'Students': const StudentsScreen(),
    'Faculty': const TeachersScreen(),
    'Classes': const ClassesScreen(),
    'Timetable': const TimetableScreen(),
    'Attendance': const AttendanceScreen(),
    'Homework': const AssignmentsScreen(),
    'Exams': const ExamsScreen(),
    'Fees': const FeesScreen(),
    'Library': const LibraryScreen(),
    'Notices': const NoticesScreen(),
    'Chat': const ChatScreen(),
    'Settings': const SettingsScreen(),
    'Staff Operations': const StaffOperationsScreen(),
    'Student Services': const StudentServicesScreen(),
    'Platform Governance': const PlatformGovernanceScreen(),
    'Communications': const CommunicationsScreen(),
    'Promotions': const PromotionsScreen(),
    'Holidays': const HolidaysEventsScreen(),
    'Events': const HolidaysEventsScreen(mode: 'events'),
    'Inter-school events': const InterSchoolEventsScreen(),
    'Notification policy': const NotificationPolicyScreen(),
    'Missing documents': const MissingDocumentsScreen(),
    'Student details': const StudentDetailScreen(
        studentId: 1, title: 'Sample Student', canManage: true),
    'Faculty details': const TeacherDetailScreen(
        teacherId: 1, title: 'Sample Faculty', canManage: true),
    'Class details': const ClassDetailScreen(classId: 1, title: 'Sample Class'),
  };
  {
    for (final dark in [false, true]) {
      for (final entry in routes.entries.indexed) {
        testWidgets('stress ${entry.$2.key} width=$width dark=$dark',
            (t) async {
          SharedPreferences.setMockInitialValues({});
          previewStressReset();
          previewStressUseRole(entry.$1 == 15 ? 'platform' : 'owner');
          t.view.physicalSize = Size(width, 840);
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.reset);
          await http.runWithClient(() async {
            await t.pumpWidget(MultiProvider(
                providers: [
                  ChangeNotifierProvider<AuthProvider>(
                      create: (_) => _Owner(platform: entry.$1 == 15)),
                  ChangeNotifierProvider<HierarchyProvider>(
                      create: (_) => previewStressHierarchyProvider())
                ],
                child: MaterialApp(
                    theme:
                        dark ? AppConstants.darkTheme : AppConstants.lightTheme,
                    builder: (c, child) => MediaQuery(
                        data:
                            MediaQuery.of(c).copyWith(disableAnimations: true),
                        child: child!),
                    home: entry.$1 >= 21
                        ? entry.$2.value
                        : AppShell(
                            selectedIndex: entry.$1,
                            onDestinationSelected: (_) {},
                            scaffoldKey: GlobalKey<ScaffoldState>(),
                            onDrawerChanged: (_) {},
                            child: entry.$2.value))));
            await t.pump(const Duration(milliseconds: 500));
            await t.pumpAndSettle(const Duration(milliseconds: 50));
            // Every initial visible screen must render with sample data and no layout exception.
            expect(find.byType(entry.$2.value.runtimeType), findsOneWidget);
            expect(t.takeException(), isNull);
            // Scroll nested vertical list when available and inspect the rendered end.
            final candidates = t
                .stateList<ScrollableState>(find.byType(Scrollable))
                .where((s) =>
                    s.position.axis == Axis.vertical &&
                    s.position.hasContentDimensions &&
                    s.position.maxScrollExtent > 0)
                .toList();
            if (candidates.isNotEmpty) {
              final target = candidates.last;
              target.position.jumpTo(target.position.maxScrollExtent);
              await t.pump();
              await t.pump(const Duration(milliseconds: 250));
              expect(t.takeException(), isNull);
            }
            await t.pumpWidget(const SizedBox.shrink());
            await t.pump(const Duration(seconds: 1));
            expect(t.takeException(), isNull);
          }, () => MockClient(previewStressFixtureResponse));
        });
      }
    }
  }
}
