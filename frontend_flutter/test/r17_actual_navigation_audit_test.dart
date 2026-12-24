import 'helpers/audited_shell_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/main.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/state/hierarchy_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import '../tool/design_preview.dart' show previewFixtureResponse;

class _Owner extends AuthProvider {
  @override
  bool get isAuthenticated => true;
  @override
  UserProfile? get user => UserProfile(
      id: 1,
      email: 'preview@example.invalid',
      fullName: 'Alex Morgan',
      userType: 'staff',
      roleKey: 'owner',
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

const _screenTypes = <String, String>{
  'Dashboard': 'DashboardScreen',
  'Students': 'StudentsScreen',
  'Faculty': 'TeachersScreen',
  'Classes': 'ClassesScreen',
  'Timetable': 'TimetableScreen',
  'Attendance': 'AttendanceScreen',
  'LMS Homework': 'AssignmentsScreen',
  'Exams & Grades': 'ExamsScreen',
  'Fees & Billing': 'FeesScreen',
  'Library': 'LibraryScreen',
  'Notice Board': 'NoticesScreen',
  'Campus Chat': 'ChatScreen',
  'Settings': 'SettingsScreen',
  'Staff Ops': 'StaffOperationsScreen',
  'Student Services': 'StudentServicesScreen',
  'Platform Governance': 'PlatformGovernanceScreen',
  'Communications': 'CommunicationsScreen',
  'Promotions': 'PromotionsScreen',
  'Holidays': 'HolidaysEventsScreen',
  'Events': 'HolidaysEventsScreen',
  'Inter-school events': 'InterSchoolEventsScreen',
  'Transport': 'TransportScreen',
  'Hostel': 'HostelScreen',
  'Grade scales': 'GradeScalesScreen',
  'Revaluations': 'RevaluationsScreen',
  'Transcripts': 'TranscriptScreen',
  'Attendance fixes': 'AttendanceCorrectionsScreen',
  'Health records': 'HealthRecordsScreen',
  'Awards and matches': 'AchievementsScreen',
  'Inventory': 'InventoryScreen',
  'Saved reports': 'SavedReportsScreen',
  'Programmes': 'ProgrammesScreen',
  'Bells and rotation': 'BellsScreen',
  'API keys': 'ApiKeysScreen',
  'Two-factor sign-in': 'MfaScreen',
  'Push notifications': 'PushScreen',
  'Campus gate': 'CampusGateScreen',
  'Campus operations': 'CampusOpsScreen',
  'Compliance': 'ComplianceScreen',
  'Report cards': 'ReportCardsScreen',
  'Board result imports': 'BoardImportScreen',
  'Teacher substitution': 'SubstitutionScreen',
  'Concessions': 'ConcessionsScreen',
  'Accounting export': 'AccountingScreen',
  'Staff documents': 'StaffDocumentsScreen',
  'Recruitment': 'RecruitmentScreen',
  'Library scan desk': 'LibraryScanScreen',
  'Guardians': 'GuardiansScreen',
  'Admissions': 'AdmissionsScreen',
  'ID cards': 'IdCardsScreen',
  'Backups': 'BackupsScreen',
};

void main() {
  testWidgets(
      'actual MainNavigationHub mobile drawer navigates every visible route and returns home',
      (t) async {
    t.view.physicalSize = const Size(390, 840);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await http.runWithClient(() async {
      await t.pumpWidget(MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>(create: (_) => _Owner()),
            ChangeNotifierProvider(create: (_) => HierarchyProvider())
          ],
          child: MaterialApp(
              theme: AppConstants.lightTheme,
              builder: (c, child) => MediaQuery(
                  data: MediaQuery.of(c).copyWith(disableAnimations: true),
                  child: child!),
              home: const MainNavigationHub())));
      await t.pumpAndSettle();
      expect(AppShell.destinations.map((d) => d.title).toSet(),
          _screenTypes.keys.toSet());
      for (final i in [
        ...List.generate(AppShell.destinations.length - 1, (i) => i + 1),
        0
      ]) {
        await openAuditedShellRoute(t, i);
        expect(t.widget<AppShell>(find.byType(AppShell)).selectedIndex, i,
            reason: AppShell.destinations[i].title);
        final title = AppShell.destinations[i].title;
        final expected = _screenTypes[title];
        expect(
            find.byWidgetPredicate((w) => w.runtimeType.toString() == expected),
            findsOneWidget,
            reason: '$title must render $expected, not another module');
        expect(t.takeException(), isNull, reason: title);
      }
      await t.pumpWidget(const SizedBox.shrink());
      await t.pump(const Duration(seconds: 1));
      expect(t.takeException(), isNull);
    }, () => MockClient(previewFixtureResponse));
  });
}
