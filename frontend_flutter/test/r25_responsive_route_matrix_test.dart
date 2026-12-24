import 'package:eduflow_app/core/responsive_layout.dart';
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
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:eduflow_app/widgets/eduflow_pull_refresh.dart';
import 'package:eduflow_app/widgets/rounded_expandable_search.dart';
import 'package:eduflow_app/widgets/module_directory_row.dart';
import 'package:eduflow_app/widgets/eduflow_paginator.dart';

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
        permissions: [],
      );
  @override
  OrgProfile? get org => OrgProfile(
        id: 1,
        name: 'Northfield Academy',
        slug: 'design-preview',
        institutionType: 'k12_school',
        currency: 'INR',
        timezone: 'Asia/Kolkata',
        subscriptionStatus: 'trial',
        planName: 'Preview',
      );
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
    'Board return': 'School details',
  },
};

// Long compliance sections are lazily built on short landscape screens.
// Prove the actual record is reachable by scrolling, not merely present
// in the backing fixture or an offstage controller.
Future<void> _revealComplianceRecord(WidgetTester t, Finder record) async {
  final route = find.byWidgetPredicate(
    (w) => w.runtimeType.toString() == 'ComplianceScreen',
  );
  final list =
      find.descendant(of: route, matching: find.byType(ListView)).first;
  final scrollable =
      find.descendant(of: list, matching: find.byType(Scrollable)).first;
  if (record.evaluate().isEmpty) {
    await t.scrollUntilVisible(record, 100,
        scrollable: scrollable, maxScrolls: 30);
  } else {
    await t.ensureVisible(record.first);
  }
  await t.pumpAndSettle();
  expect(record.hitTestable(), findsWidgets,
      reason: 'Compliance record must be visible in its scrollable body');
}

Future<void> _checkCampusMenu(WidgetTester t) async {
  const title = 'Campus operations';
  final route = find.byWidgetPredicate(
    (w) => w.runtimeType.toString() == 'CampusOpsScreen',
  );
  final list = find
      .descendant(
        of: route,
        matching: find.byType(ListView),
      )
      .first;
  final scrollable = find
      .descendant(
        of: list,
        matching: find.byType(Scrollable),
      )
      .first;
  final position = t.state<ScrollableState>(scrollable).position;
  // The entire page can fit on a very tall desktop. That is successful
  // adaptive layout, not a missing scrollable; still check the final action
  // and real pagination when there is no overflow to scroll.
  expect(find.byType(ModuleDirectoryRow), findsWidgets,
      reason: '$title has populated directory records');
  if (position.maxScrollExtent == 0) {
    expect(find.byType(EduFlowPaginator).hitTestable(), findsWidgets,
        reason: '$title complete page and pagination fit without scrolling');
  }
  // Lazy slivers refine estimated extents as new rows are shown.
  for (var attempt = 0;
      attempt < 5 && position.maxScrollExtent > 0;
      attempt++) {
    position.jumpTo(position.maxScrollExtent);
    await t.pumpAndSettle();
  }
  final menus = find.byTooltip('Incident actions').hitTestable();
  if (menus.evaluate().isEmpty) {
    // The final scroll extent may now be occupied by the intentional
    // paginated directory footer rather than a record. It must be usable,
    // and the final record menu must remain reachable by a short scroll.
    expect(find.byType(EduFlowPaginator).hitTestable(), findsWidgets,
        reason: '$title footer is real pagination, not an empty FAB shelf');
    for (var attempt = 1; attempt <= 4 && menus.evaluate().isEmpty; attempt++) {
      position.jumpTo((position.maxScrollExtent - 110.0 * attempt)
          .clamp(0.0, position.maxScrollExtent)
          .toDouble());
      await t.pumpAndSettle();
    }
  }
  expect(menus, findsWidgets,
      reason: '$title final row actions remain reachable above pagination');
  // A hit-testable center does not guarantee the entire touch target is
  // visible. On a short landscape viewport, pagination may be below or
  // above a partially visible row. Scroll that same action fully into view
  // instead of treating a normal intermediate scroll position as a defect.
  final menu = menus.last;
  final viewport = t.getRect(list);
  final before = t.getRect(menu);
  if (before.top < viewport.top || before.bottom > viewport.bottom) {
    await Scrollable.ensureVisible(t.element(menu), alignment: 0.5);
    await t.pumpAndSettle();
  }
  final menuRect = t.getRect(menu);
  final listRect = t.getRect(list);
  final row =
      find.ancestor(of: menu, matching: find.byType(ModuleDirectoryRow)).first;
  expect(menuRect.center.dx, greaterThan(t.getRect(row).center.dx),
      reason: '$title trailing menu belongs at the end of its own LTR row');
  expect(menuRect.width, greaterThanOrEqualTo(48),
      reason: '$title trailing action retains the touch target');
  expect(menuRect.height, greaterThanOrEqualTo(48));
  expect(menuRect.top, greaterThanOrEqualTo(listRect.top - 1),
      reason: '$title trailing action must be fully visible');
  expect(menuRect.bottom, lessThanOrEqualTo(listRect.bottom + 1),
      reason: '$title last menu cannot be clipped');
  final fab = find.byType(FloatingActionButton).hitTestable();
  if (fab.evaluate().isNotEmpty) {
    expect(menuRect.overlaps(t.getRect(fab.first)), isFalse,
        reason: '$title final action must not overlap the FAB');
  }
  final capsule = find.byKey(const ValueKey('phone-tab-capsule'));
  if (capsule.evaluate().isNotEmpty) {
    expect(menuRect.overlaps(t.getRect(capsule)), isFalse,
        reason: '$title final action must not overlap navigation');
  }
  await t.tap(menu);
  await t.pumpAndSettle();
  expect(
    find.text('View details'),
    findsWidgets,
    reason: '$title final row menu should open without obstruction',
  );
  Navigator.of(t.element(find.text('View details').first)).pop();
  await t.pumpAndSettle();
  final restoredPosition = t.state<ScrollableState>(scrollable).position;
  restoredPosition.jumpTo(restoredPosition.minScrollExtent);
  await t.pumpAndSettle();
  expect(t.takeException(), isNull, reason: '$title scrolling');
}

void main() {
  // Each is a logical viewport, not a claim of physical Android/browser QA.
  const profiles = [
    (size: Size(360, 800), scale: 1.0, collapsed: false),
    (size: Size(430, 932), scale: 1.3, collapsed: false),
    (size: Size(768, 430), scale: 1.0, collapsed: false),
    (size: Size(853, 1138), scale: 1.0, collapsed: false),
    (size: Size(1024, 768), scale: 1.3, collapsed: false),
    (size: Size(1440, 900), scale: 1.0, collapsed: false),
    (size: Size(1920, 1080), scale: 1.0, collapsed: false),
    (size: Size(2560, 1440), scale: 1.0, collapsed: false),
    (size: Size(1024, 768), scale: 1.3, collapsed: true),
    (size: Size(1920, 1080), scale: 1.0, collapsed: true),
  ];
  for (final profile in profiles) {
    final width = profile.size.width;
    final compact = width < 900;
    for (final dark in [false, true]) {
      testWidgets(
        'responsive preview all routes at ${profile.size} scale=${profile.scale} collapsed=${profile.collapsed} dark=$dark',
        (t) async {
          previewStressReset();
          previewStressUseRole("owner");
          addTearDown(previewStressReset);
          t.view.physicalSize = profile.size;
          t.view.devicePixelRatio = 1;
          addTearDown(t.view.reset);
          final previousError = FlutterError.onError;
          FlutterError.onError = (details) {
            debugPrint(details.toString());
            previousError?.call(details);
          };
          try {
            await http.runWithClient(() async {
              await t.pumpWidget(
                MultiProvider(
                  providers: [
                    ChangeNotifierProvider<AuthProvider>(
                        create: (_) => _Owner()),
                    ChangeNotifierProvider<HierarchyProvider>(
                      create: (_) => previewStressHierarchyProvider(),
                    ),
                  ],
                  child: MaterialApp(
                    theme:
                        dark ? AppConstants.darkTheme : AppConstants.lightTheme,
                    builder: (c, child) => MediaQuery(
                      data: MediaQuery.of(c).copyWith(
                        disableAnimations: true,
                        textScaler: TextScaler.linear(profile.scale),
                      ),
                      child: child!,
                    ),
                    home: const MainNavigationHub(previewSampleData: true),
                  ),
                ),
              );
              await t.pumpAndSettle();
              if (profile.collapsed) {
                await t.tap(find.byTooltip('Collapse sidebar'));
                await t.pumpAndSettle();
                expect(find.byTooltip('Expand sidebar'), findsOneWidget);
              }
              expect(
                AppShell.destinations.map((d) => d.title).toSet(),
                _screenTypes.keys.toSet(),
              );
              for (final i in [
                ...List.generate(
                    AppShell.destinations.length - 1, (i) => i + 1),
                0,
              ]) {
                await openAuditedShellRoute(t, i);
                expect(
                  t.widget<AppShell>(find.byType(AppShell)).selectedIndex,
                  i,
                  reason: AppShell.destinations[i].title,
                );
                final title = AppShell.destinations[i]
                    .title; // Actual selected route, not a mock screen.
                debugPrint(
                  'R25 QA ${profile.size} scale=${profile.scale} collapsed=${profile.collapsed} dark=$dark: $title',
                );
                expect(
                  find.descendant(
                      of: find.byType(AppBar),
                      matching: find.byType(EduFlowBackButton)),
                  findsNothing,
                  reason:
                      '$title is a top-level sidebar or bottom navigation destination',
                );
                expect(
                  find.descendant(
                      of: find.byType(AppBar),
                      matching: find.byType(BackButton)),
                  findsNothing,
                  reason:
                      '$title must not show an implicit platform back arrow',
                );
                if (compact) {
                  expect(find.byTooltip('Open navigation menu'), findsOneWidget,
                      reason: '$title retains menu access');
                }
                if (title != 'Dashboard' && compact) {
                  expect(
                    find.byType(AppBar),
                    findsOneWidget,
                    reason:
                        '$title must use only the shell header, not a second banner',
                  );
                  expect(
                    find.byTooltip('Reload'),
                    findsNothing,
                    reason: '$title uses pull-to-refresh',
                  );
                  expect(
                    find.byTooltip('Refresh'),
                    findsNothing,
                    reason: '$title must not show a permanent refresh button',
                  );
                }
                if (!compact) {
                  expect(find.byTooltip('Open navigation menu'), findsNothing,
                      reason: '$title has only the permanent rail control');
                  expect(
                      find.byTooltip(profile.collapsed
                          ? 'Expand sidebar'
                          : 'Collapse sidebar'),
                      findsOneWidget);
                  final measure =
                      find.byKey(const ValueKey('desktop-content-measure'));
                  expect(measure, findsOneWidget);
                  final pane =
                      t.getRect(find.byKey(const ValueKey('desktop-content')));
                  final body = t.getRect(measure);
                  final cap = title == 'Dashboard'
                      ? EduFlowResponsive.desktopContentMaxWidth
                      : EduFlowResponsive.directoryMaxWidth;
                  final available =
                      pane.width - 2 * EduFlowResponsive.desktopContentGutter;
                  expect(body.width, closeTo(available.clamp(0, cap), 1),
                      reason: '$title fills its available centered workspace');
                  expect(body.center.dx, closeTo(pane.center.dx, 1),
                      reason:
                          '$title stays centered inside its own rail-adjusted pane');
                }
                final expected = _screenTypes[title];
                expect(
                  find.byWidgetPredicate(
                    (w) => w.runtimeType.toString() == expected,
                  ),
                  findsOneWidget,
                  reason: '$title must render $expected, not another module',
                );
                // The importer operates on a locally selected CSV draft; there
                // is no server list to reload and refreshing must not discard it.
                if (title != 'Board result imports') {
                  expect(
                    find.byType(EduFlowPullRefresh),
                    findsWidgets,
                    reason:
                        '$title must use the shared data refresh interaction',
                  );
                }
                if (compact &&
                    const [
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
                      'Teacher substitution',
                    ].contains(title)) {
                  final search = find.byType(RoundedExpandableSearch);
                  expect(
                    search,
                    findsWidgets,
                    reason: '$title must use the shared top search',
                  );
                  // At compact width, a second title/banner would otherwise push
                  // the directory's principal search below the first 120 pixels.
                  final searchTop = t.getTopLeft(search.first).dy;
                  expect(
                    searchTop,
                    lessThan(170),
                    reason:
                        '$title search starts immediately beneath the app header',
                  );
                }
                if (const [
                  'Grade scales',
                  'Transcripts',
                  'Revaluations',
                  'Attendance fixes',
                  'Campus operations',
                  'Bells and rotation',
                  'Concessions',
                ].contains(title)) {
                  expect(
                    find.byType(ModuleDirectoryRow),
                    findsWidgets,
                    reason:
                        '$title populated list must use compact tappable rows',
                  );
                }
                if (title == 'Transcripts') {
                  expect(
                    find.textContaining('{id:'),
                    findsNothing,
                    reason: 'Raw API object must not be user-facing',
                  );
                  expect(find.textContaining('exam_type:'), findsNothing);
                }
                if (title == 'Bells and rotation') {
                  expect(
                    find.textContaining(
                      'Today: Regular school day · A week · 6 slots',
                    ),
                    findsOneWidget,
                  );
                }
                final primary = _primaryData[title];
                if (primary != null) {
                  if (title == 'Compliance') {
                    await _revealComplianceRecord(
                        t, find.textContaining(primary));
                  }
                  expect(
                    find.textContaining(primary),
                    findsWidgets,
                    reason:
                        '$title must render fictional populated records: $primary',
                  );
                }
                // Campus Ops was the observed 768x430 overflow. A synthetic
                // list with a fixed tail is insufficient: verify the actual
                // populated final row and its trailing menu in every profile.
                if (title == 'Campus operations') {
                  await _checkCampusMenu(t);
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
                      matching: find.byWidgetPredicate(
                        (w) => w is EduFlowFilterTabs,
                      ),
                    );
                    if (strip.evaluate().isNotEmpty) {
                      await t.drag(strip.first, const Offset(-240, 0));
                      await t.pumpAndSettle();
                    }
                  }
                  expect(
                    tab.hitTestable(),
                    findsOneWidget,
                    reason: '$title tab ${entry.key}',
                  );
                  await t.tap(tab);
                  await t.pump(const Duration(milliseconds: 500));
                  await t.pump(const Duration(milliseconds: 500));
                  if (title == 'Compliance') {
                    final list = find.byKey(ValueKey(
                        entry.key == 'UDISE+ export'
                            ? 'compliance-export'
                            : 'compliance-board'));
                    expect(list, findsOneWidget);
                    final scrollable = find
                        .descendant(of: list, matching: find.byType(Scrollable))
                        .first;
                    final position =
                        t.state<ScrollableState>(scrollable).position;
                    expect(
                        position.pixels, closeTo(position.minScrollExtent, 1),
                        reason:
                            'Different compliance workflows start at the top');
                    await _revealComplianceRecord(
                        t, find.textContaining(entry.value));
                  }
                  expect(
                    find.textContaining(entry.value),
                    findsWidgets,
                    reason: '$title ${entry.key} populated record',
                  );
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
                    expect(label, findsWidgets,
                        reason: '$title visible record');
                    await t.tap(label.first);
                    await t.pumpAndSettle();
                    final nav = t.state<NavigatorState>(
                      find
                          .descendant(
                              of: find.byType(AppShell),
                              matching: find.byType(Navigator))
                          .first,
                    );
                    expect(
                      nav.canPop(),
                      isTrue,
                      reason: '$title record opens a nested route',
                    );
                    expect(
                      t.takeException(),
                      isNull,
                      reason: '$title nested route',
                    );
                    if (title == 'Transcripts') {
                      final exams =
                          find.byType(ModuleDirectoryRow).hitTestable();
                      expect(
                        exams,
                        findsWidgets,
                        reason: 'selected student has linked exam data',
                      );
                      // First row may be student summary, select an actual exam by
                      // its labelled record type instead.
                      final examRows = find
                          .byWidgetPredicate(
                            (w) =>
                                w is ModuleDirectoryRow &&
                                w.menuTooltip.contains('Exam'),
                          )
                          .hitTestable();
                      if (examRows.evaluate().isNotEmpty) {
                        final exam = examRows.first;
                        await t.tap(
                          find
                              .descendant(
                                of: exam,
                                matching: find.text(
                                  t.widget<ModuleDirectoryRow>(exam).title,
                                ),
                              )
                              .first,
                        );
                        await t.pumpAndSettle();
                        expect(
                          t.takeException(),
                          isNull,
                          reason: 'transcript exam detail',
                        );
                        nav.pop();
                        await t.pumpAndSettle();
                      }
                    }
                    nav.pop();
                    await t.pumpAndSettle();
                    expect(
                      t.widget<AppShell>(find.byType(AppShell)).selectedIndex,
                      i,
                    );
                  }
                }
                expect(t.takeException(), isNull, reason: title);
              }
              await t.pumpWidget(const SizedBox.shrink());
              await t.pump(const Duration(seconds: 1));
              expect(t.takeException(), isNull);
            }, () => MockClient(previewStressFixtureResponse));
          } finally {
            FlutterError.onError = previousError;
          }
        },
      );
    }
  }

  testWidgets(
      'Campus operations keeps search on live portrait to landscape resize',
      (t) async {
    previewStressReset();
    previewStressUseRole('owner');
    addTearDown(previewStressReset);
    t.view.physicalSize = const Size(430, 932);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await http.runWithClient(() async {
      await t.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>(create: (_) => _Owner()),
          ChangeNotifierProvider<HierarchyProvider>(
              create: (_) => previewStressHierarchyProvider()),
        ],
        child: MaterialApp(
          theme: AppConstants.lightTheme,
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(disableAnimations: true),
            child: child!,
          ),
          home: const MainNavigationHub(previewSampleData: true),
        ),
      ));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Open navigation menu'));
      await t.pumpAndSettle();
      final campus = AppShell.destinations.indexWhere(
        (d) => d.title == 'Campus operations',
      );
      final destination = find.byKey(ValueKey('sidebar-destination-$campus'));
      await t.ensureVisible(destination);
      await t.tap(destination);
      await t.pumpAndSettle();
      final search = find
          .descendant(
              of: find.byType(RoundedExpandableSearch),
              matching: find.byType(TextField))
          .first;
      await t.enterText(search, 'Aarav Sharma');
      await t.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      t.view.physicalSize = const Size(768, 430);
      await t.pumpAndSettle();
      expect(t.widget<TextField>(search).controller!.text, 'Aarav Sharma');
      expect(find.text('Aarav Sharma (Sample)'), findsWidgets);
      await t.enterText(search, '');
      await t.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await t.pumpAndSettle();
      await _checkCampusMenu(t);
      expect(t.takeException(), isNull);
      t.view.physicalSize = const Size(430, 932);
      await t.pumpAndSettle();
      expect(t.widget<TextField>(search).controller!.text, '');
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    }, () => MockClient(previewStressFixtureResponse));
  });
}
