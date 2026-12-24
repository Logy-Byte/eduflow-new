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
import 'package:eduflow_app/widgets/eduflow_ui_components.dart';
import 'package:eduflow_app/widgets/eduflow_pull_refresh.dart';
import 'package:eduflow_app/widgets/rounded_expandable_search.dart';
import 'package:eduflow_app/widgets/module_directory_row.dart';
import '../tool/design_preview.dart'
    show
        previewStressFixtureResponse,
        previewStressHierarchyProvider,
        previewStressReset,
        previewStressUseRole;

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

const _primaryData = <String, String>{
  'Transport': 'Northfield Loop',
  'Hostel': 'Sample Cedar House',
  'Grade scales': 'Sample school scale',
  'Revaluations': 'Aarav Sharma (Sample)',
  'Attendance fixes': 'Aarav Sharma (Sample)',
  'Health records': 'Aarav Sharma (Sample)',
  'Awards and matches': 'Reading award',
  'Inventory': 'Sample lab microscopes',
  'Saved reports': 'Sample monthly attendance',
  'Programmes': 'Sample Foundation Programme',
  'Bells and rotation': 'Regular school day',
  'API keys': 'Sample accounts integration',
  'Campus operations': 'Aarav Sharma (Sample)',
  'Compliance': 'Sample District',
  'Report cards': 'Aarav Sharma (Sample)',
  'Transcripts': 'Aarav Sharma (Sample)',
  'Teacher substitution': 'covers',
  'Concessions': 'Aarav Sharma (Sample)',
  'Accounting export': 'By payment mode',
};

const _tabData = <String, Map<String, String>>{
  'Awards and matches': {'Matches': 'Badminton'},
  'Bells and rotation': {'Rotations': 'Alternating timetable'},
  'Campus operations': {
    'PTM slots': 'Aarav Sharma (Sample)',
    'Surveys': 'Sample term feedback',
  },
  'API keys': {'Webhooks': 'example.invalid/events'},
  'Compliance': {
    'UDISE+ export': 'Fictional UDISE+ sample data',
    'Board return': 'School details'
  },
};

void main() {
  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets(
          'populated preview actual drawer renders all routes at $width dark=$dark',
          (t) async {
        previewStressReset();
        previewStressUseRole("owner");
        addTearDown(previewStressReset);
        t.view.physicalSize = Size(width, 840);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await http.runWithClient(() async {
          await t.pumpWidget(MultiProvider(
              providers: [
                ChangeNotifierProvider<AuthProvider>(create: (_) => _Owner()),
                ChangeNotifierProvider<HierarchyProvider>(
                    create: (_) => previewStressHierarchyProvider())
              ],
              child: MaterialApp(
                  theme:
                      dark ? AppConstants.darkTheme : AppConstants.lightTheme,
                  builder: (c, child) => MediaQuery(
                      data: MediaQuery.of(c).copyWith(disableAnimations: true),
                      child: child!),
                  home: const MainNavigationHub(previewSampleData: true))));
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
            if (title != 'Dashboard') {
              expect(find.byType(AppBar), findsOneWidget,
                  reason:
                      '$title must use only the shell header, not a second banner');
              expect(find.byTooltip('Reload'), findsNothing,
                  reason: '$title uses pull-to-refresh');
              expect(find.byTooltip('Refresh'), findsNothing,
                  reason: '$title must not show a permanent refresh button');
            }
            final expected = _screenTypes[title];
            expect(
                find.byWidgetPredicate(
                    (w) => w.runtimeType.toString() == expected),
                findsOneWidget,
                reason: '$title must render $expected, not another module');
            // The importer operates on a locally selected CSV draft; there
            // is no server list to reload and refreshing must not discard it.
            if (title != 'Board result imports') {
              expect(find.byType(EduFlowPullRefresh), findsWidgets,
                  reason:
                      '$title must use the shared data refresh interaction');
            }
            if (const [
              'Communications',
              'Grade scales',
              'Transcripts',
              'Revaluations',
              'Attendance fixes',
              'Awards and matches',
              'Campus operations',
              'Health records',
              'Bells and rotation',
              'Inventory',
              'Saved reports',
              'Concessions',
              'Teacher substitution'
            ].contains(title)) {
              final search = find.byType(RoundedExpandableSearch);
              expect(search, findsWidgets,
                  reason: '$title must use the shared top search');
              // At compact width, a second title/banner would otherwise push
              // the directory's principal search below the first 120 pixels.
              final searchTop = t.getTopLeft(search.first).dy;
              expect(searchTop, lessThan(140),
                  reason:
                      '$title search starts immediately beneath the app header');
            }
            if (const [
              'Grade scales',
              'Transcripts',
              'Revaluations',
              'Attendance fixes',
              'Campus operations',
              'Bells and rotation',
              'Concessions'
            ].contains(title)) {
              expect(find.byType(ModuleDirectoryRow), findsWidgets,
                  reason:
                      '$title populated list must use compact tappable rows');
            }
            if (title == 'Transcripts') {
              expect(find.textContaining('{id:'), findsNothing,
                  reason: 'Raw API object must not be user-facing');
              expect(find.textContaining('exam_type:'), findsNothing);
            }
            if (title == 'Bells and rotation') {
              expect(
                  find.textContaining(
                      'Today: Regular school day · A week · 6 slots'),
                  findsOneWidget);
            }
            final primary = _primaryData[title];
            if (primary != null) {
              expect(find.textContaining(primary), findsWidgets,
                  reason:
                      '$title must render fictional populated records: $primary');
            }
            for (final entry
                in (_tabData[title] ?? const <String, String>{}).entries) {
              final tab = find.text(entry.key);
              expect(tab, findsOneWidget);
              await t.ensureVisible(tab);
              await t.pumpAndSettle();
              if (tab.hitTestable().evaluate().isEmpty) {
                final strip = find.ancestor(
                    of: tab,
                    matching:
                        find.byWidgetPredicate((w) => w is EduFlowFilterTabs));
                if (strip.evaluate().isNotEmpty) {
                  await t.drag(strip.first, const Offset(-240, 0));
                  await t.pumpAndSettle();
                }
              }
              expect(tab.hitTestable(), findsOneWidget,
                  reason: '$title tab ${entry.key}');
              await t.tap(tab);
              await t.pump(const Duration(milliseconds: 500));
              await t.pump(const Duration(milliseconds: 500));
              expect(find.textContaining(entry.value), findsWidgets,
                  reason: '$title ${entry.key} populated record');
            }
            // Verify actual record navigation through the same shell entry point.
            // Computed drawers and directory selections have separate targeted tests.
            if (const [
              'Communications',
              'Grade scales',
              'Transcripts',
              'Revaluations',
              'Attendance fixes',
              'Awards and matches',
              'Campus operations',
              'Bells and rotation',
              'Inventory',
              'Saved reports',
              'Programmes',
              'Concessions',
              'Teacher substitution',
            ].contains(title)) {
              final rows = find.byType(ModuleDirectoryRow).hitTestable();
              if (rows.evaluate().isNotEmpty) {
                final row = rows.first;
                final record = t.widget<ModuleDirectoryRow>(row);
                final label = find
                    .descendant(of: row, matching: find.text(record.title))
                    .hitTestable();
                expect(label, findsWidgets, reason: '$title visible record');
                await t.tap(label.first);
                await t.pumpAndSettle();
                // Details now live in the persistent workspace Navigator,
                // not the app-level Navigator that owns module history.
                final nav = Navigator.of(t.element(find.byType(AppBar).first));
                expect(nav.canPop(), isTrue,
                    reason: '$title record opens a nested route');
                expect(t.takeException(), isNull,
                    reason: '$title nested route');
                if (title == 'Transcripts') {
                  final exams = find.byType(ModuleDirectoryRow).hitTestable();
                  expect(exams, findsWidgets,
                      reason: 'selected student has linked exam data');
                  // First row may be student summary, select an actual exam by
                  // its labelled record type instead.
                  final examRows = find
                      .byWidgetPredicate((w) =>
                          w is ModuleDirectoryRow &&
                          w.menuTooltip.contains('Exam'))
                      .hitTestable();
                  if (examRows.evaluate().isNotEmpty) {
                    final exam = examRows.first;
                    await t.tap(find
                        .descendant(
                            of: exam,
                            matching: find
                                .text(t.widget<ModuleDirectoryRow>(exam).title))
                        .first);
                    await t.pumpAndSettle();
                    expect(t.takeException(), isNull,
                        reason: 'transcript exam detail');
                    nav.pop();
                    await t.pumpAndSettle();
                  }
                }
                nav.pop();
                await t.pumpAndSettle();
                expect(
                    t.widget<AppShell>(find.byType(AppShell)).selectedIndex, i);
              }
            }
            expect(t.takeException(), isNull, reason: title);
          }
          await t.pumpWidget(const SizedBox.shrink());
          await t.pump(const Duration(seconds: 1));
          expect(t.takeException(), isNull);
        }, () => MockClient(previewStressFixtureResponse));
      });
    }
  }
}
