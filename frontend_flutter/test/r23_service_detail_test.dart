import 'dart:convert';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/screens/attendance_corrections_screen.dart';
import 'package:eduflow_app/screens/revaluations_screen.dart';
import 'package:eduflow_app/screens/transcript_screen.dart';
import 'package:eduflow_app/screens/health_records_screen.dart';
import 'package:eduflow_app/screens/report_cards_screen.dart';
import 'package:eduflow_app/screens/inventory_screen.dart';
import 'package:eduflow_app/screens/transport_screen.dart';
import 'package:eduflow_app/screens/hostel_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_ui_components.dart';
import 'package:eduflow_app/widgets/module_directory_row.dart';
import 'package:eduflow_app/widgets/service_directory_controls.dart';
import '../tool/design_preview.dart'
    show previewStressFixtureResponse, previewStressReset, previewStressUseRole;

class _Auth extends AuthProvider {
  final String role;
  _Auth(this.role);
  @override
  UserProfile? get user => UserProfile(
      id: 1,
      email: 'preview@example.invalid',
      fullName: 'Sample tester',
      userType: role == 'owner' ? 'staff' : role,
      roleKey: role,
      roleName: role,
      permissions: []);
  @override
  bool hasPermission(String _) => role == 'owner';
}

Future<void> _mount(WidgetTester t, Widget child, double width, bool dark,
    {String role = 'owner'}) async {
  t.view.physicalSize = Size(width, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
    key: UniqueKey(),
    create: (_) => _Auth(role),
    child: MaterialApp(
      theme: dark ? AppConstants.darkTheme : AppConstants.lightTheme,
      home: child,
    ),
  ));
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Future<void> _assertTopSearch(WidgetTester t, Finder next) async {
  final search = find.byType(ServiceDirectorySearch).first;
  expect(search, findsOneWidget);
  expect(
      t.getBottomLeft(search).dy, lessThanOrEqualTo(t.getTopLeft(next).dy + 1));
}

Future<void> _search(WidgetTester t, String text) async {
  await t.enterText(
      find.descendant(
          of: find.byType(ServiceDirectorySearch).first,
          matching: find.byType(TextField)),
      text);
  await t.pumpAndSettle();
}

Future<void> _tapAndBack(
    WidgetTester t, String label, String heading, String detail) async {
  final directoryLabel = find.descendant(
      of: find.byType(ModuleDirectoryRow), matching: find.text(label));
  final target = directoryLabel.evaluate().isNotEmpty
      ? directoryLabel.first
      : find.text(label).first;
  await t.ensureVisible(target);
  await t.tap(target);
  await t.pumpAndSettle();
  expect(find.text(heading), findsOneWidget);
  expect(find.text(detail), findsOneWidget);
  expect(t.takeException(), isNull);
  await t.pageBack();
  await t.pumpAndSettle();
}

void main() {
  for (final width in [320.0, 390.0, 1200.0]) {
    for (final dark in [false, true]) {
      testWidgets('transcript and review detail from real fixture $width $dark',
          (t) async {
        previewStressReset();
        previewStressUseRole('owner');
        addTearDown(previewStressReset);
        await http.runWithClient(() async {
          // Obtain exact expected nested-shape record from the same preview endpoint.
          final res = await previewStressFixtureResponse(http.Request(
              'GET',
              Uri.parse(
                  'https://preview.example.invalid/api/exams/students/1/transcript')));
          final fixture = jsonDecode(res.body) as Map;
          final exam = (fixture['exams'] as List).first as Map;
          final rawName = exam['exam'];
          final examName =
              rawName is Map ? rawName['name'] as String : rawName as String;
          final subject = (exam['subjects'] as List).first as Map;
          await _mount(
              t, const TranscriptScreen(selectFirstStudent: true), width, dark);
          final selector = find.byWidgetPredicate(
              (w) => w is EduFlowSearchSelect<Map<String, dynamic>>);
          await _assertTopSearch(t, selector);
          expect(
              find.widgetWithText(ModuleDirectoryRow, 'Aarav Sharma (Sample)'),
              findsOneWidget);
          expect(find.textContaining('Admission QA-'), findsNothing);
          expect(find.textContaining('{id:'), findsNothing);
          expect(find.text(examName), findsOneWidget);
          final examRow = t.widget<ModuleDirectoryRow>(
              find.widgetWithText(ModuleDirectoryRow, examName));
          expect(examRow.captionColor,
              dark ? Colors.green.shade300 : Colors.green.shade800);
          await _search(t, 'missing impossible result');
          expect(find.text('No matching exam results'), findsOneWidget);
          await _search(t, examName);
          await _tapAndBack(
              t,
              examName,
              'Exam result',
              'Marks ${subject['marks_obtained']} / ${subject['max_marks']}${subject['grade_letter'] == null ? '' : ' · Grade ${subject['grade_letter']}'}${subject['passed'] is! bool ? '' : subject['passed'] == true ? ' · Passed' : ' · Not passed'}');
          await _mount(t, const RevaluationsScreen(), width, dark);
          await _assertTopSearch(t, find.byType(EduFlowFilterMenu<String>));
          expect(find.text('Sample marks review'), findsNothing);
          final row =
              find.widgetWithText(ModuleDirectoryRow, 'Aarav Sharma (Sample)');
          expect(
              t
                  .getCenter(find.descendant(
                      of: row.first,
                      matching: find.byTooltip('Request actions')))
                  .dx,
              greaterThan(t
                  .getCenter(find.descendant(
                      of: row.first,
                      matching: find.text('Aarav Sharma (Sample)')))
                  .dx));
          await _tapAndBack(t, 'Aarav Sharma (Sample)', 'Revaluation request',
              'Sample marks review');
          await _mount(t, const AttendanceCorrectionsScreen(), width, dark);
          await _assertTopSearch(t, find.byType(EduFlowFilterMenu<String>));
          expect(find.text('Sample register review'), findsNothing);
          await _tapAndBack(t, 'Aarav Sharma (Sample)', 'Attendance correction',
              'Sample register review');
          // Pending -> Approved retains actual endpoint query and list state.
          await t.tap(find.byType(EduFlowFilterMenu<String>));
          await t.pumpAndSettle();
          await t.tap(find.text('Approved').last);
          await t.pumpAndSettle();
          expect(find.text('Nothing approved'), findsOneWidget);
        }, () => MockClient(previewStressFixtureResponse));
      });
      testWidgets('service list details and order $width $dark', (t) async {
        previewStressReset();
        previewStressUseRole('owner');
        addTearDown(previewStressReset);
        await http.runWithClient(() async {
          await _mount(t, const HealthRecordsScreen(selectFirstStudent: true),
              width, dark);
          await _assertTopSearch(t, find.byType(EduFlowFilterMenu<String>));
          expect(find.text('Sample immunisation'), findsOneWidget);
          expect(find.text('Fictional care note; no real health information'),
              findsNothing);
          await _tapAndBack(t, 'Sample immunisation', 'Health record',
              'Fictional care note; no real health information');
          await _mount(t, const InventoryScreen(), width, dark);
          await _assertTopSearch(t, find.byType(EduFlowFilterTabs<String>));
          final item = (await previewStressFixtureResponse(http.Request(
              'GET',
              Uri.parse(
                  'https://preview.example.invalid/api/inventory/items'))));
          final itemRow = (jsonDecode(item.body) as List).first as Map;
          await _tapAndBack(t, itemRow['name'].toString(), 'Inventory item',
              itemRow['category'].toString());
          await _mount(t, const TransportScreen(), width, dark);
          await _assertTopSearch(t, find.byType(EduFlowFilterTabs<String>));
          final routeResponse = await previewStressFixtureResponse(http.Request(
              'GET',
              Uri.parse(
                  'https://preview.example.invalid/api/transport/routes')));
          final route = (jsonDecode(routeResponse.body) as List).first;
          await t.tap(find.text(route['name']).first);
          await t.pumpAndSettle();
          expect(find.byType(ServiceDirectorySearch), findsOneWidget);
          expect(find.text('Stops in order'), findsOneWidget);
          final routeDetail = await previewStressFixtureResponse(http.Request(
              'GET',
              Uri.parse(
                  'https://preview.example.invalid/api/transport/routes/${route['id']}')));
          final bus = (jsonDecode(routeDetail.body)['vehicles'] as List).first;
          final busTile = find.descendant(
              of: find.byType(ServiceRecordTile),
              matching: find.text(bus['registration']));
          await _search(t, bus['registration'].toString());
          await t.ensureVisible(busTile);
          await t.tap(busTile);
          await t.pumpAndSettle();
          expect(find.text('Seat capacity'), findsOneWidget);
          expect(find.text('Bus details'), findsOneWidget);
          expect(find.byTooltip('Copy phone'), findsOneWidget);
          await t.tap(find.text('Edit'));
          await t.pumpAndSettle();
          expect(find.text('Edit bus'), findsOneWidget);
          await t.tap(find.byTooltip('Close').last);
          await t.pumpAndSettle();
          expect(find.text('Bus details'), findsOneWidget);
          await t.tap(find.text('Delete'));
          await t.pumpAndSettle();
          expect(find.text('Remove this bus?'), findsOneWidget);
          await t.tap(find.text('Cancel'));
          await t.pumpAndSettle();
          expect(find.text('Bus details'), findsOneWidget);
          await t.pageBack();
          await t.pumpAndSettle();
          expect(busTile, findsOneWidget);
          await t.pageBack();
          await t.pumpAndSettle();
          await _mount(t, const HostelScreen(), width, dark);
          await t.tap(find.text('Sample Birch House'));
          await t.pumpAndSettle();
          expect(find.byType(ServiceDirectorySearch), findsOneWidget);
          expect(find.text('Floor 2 · 4 beds\n4 available · 0 occupied'),
              findsOneWidget);
          expect(find.text('Available beds'), findsOneWidget);
          expect(find.text('House type'), findsOneWidget);
          expect(find.text('Girls'), findsOneWidget);
          expect(find.text('2 · 4 bed(s)'), findsNothing);
          final room = find.text('Room 201');
          await t.ensureVisible(room);
          await t.tap(room);
          await t.pumpAndSettle();
          if (find.textContaining(' · Available').evaluate().isEmpty) {
            await t.tap(room);
            await t.pumpAndSettle();
          }
          expect(find.textContaining(' · Available'), findsNWidgets(4));
          expect(t.takeException(), isNull);
          await t.pageBack();
          await t.pumpAndSettle();
          await _mount(t, const ReportCardsScreen(selectFirstStudent: true),
              width, dark);
          expect(find.byType(EduFlowFilterMenu<int>), findsOneWidget);
          expect(find.textContaining('Northfield Academy'), findsWidgets);
          expect(t.takeException(), isNull);
        }, () => MockClient(previewStressFixtureResponse));
      });
    }
  }

  testWidgets(
      'family transcript omits unpublished even if a backend fixture returns it',
      (t) async {
    final requests = <Uri>[];
    final students = [
      {'id': 1, 'full_name': 'Linked sample child', 'class_name': 'Class 7'}
    ];
    final exams = [
      {
        'exam': 'Public assessment',
        'published': true,
        'result': 'PASS',
        'subjects': []
      },
      {
        'exam': {'id': 99, 'name': 'Private unpublished draft'},
        'published': false,
        'result': 'pass',
        'subjects': []
      },
    ];
    await http.runWithClient(() async {
      await _mount(
          t, const TranscriptScreen(selectFirstStudent: true), 390, false,
          role: 'parent');
      expect(find.text('Public assessment'), findsOneWidget);
      expect(find.text('Private unpublished draft'), findsNothing);
      expect(find.byType(EduFlowFilterMenu<bool>), findsNothing);
      expect(
          requests
              .any((u) => u.queryParameters.containsKey('include_unpublished')),
          isFalse);
    },
        () => MockClient((req) async {
              requests.add(req.url);
              return http.Response(
                  jsonEncode(req.url.path.endsWith('/students')
                      ? students
                      : {'student': students.first, 'exams': exams}),
                  200,
                  headers: {'content-type': 'application/json'});
            }));
  });
  testWidgets(
      'nested transcript grade is human-readable and stale student requests cannot overwrite',
      (t) async {
    final oldResponse = Completer<http.Response>();
    final students = <Map<String, dynamic>>[
      {'id': 1, 'name': 'Old student', 'class_name': 'Class A'},
      {'id': 2, 'full_name': 'New student', 'class_name': 'Class B'},
    ];
    http.Response response(dynamic data) => http.Response(jsonEncode(data), 200,
        headers: {'content-type': 'application/json'});
    final second = {
      'student': students[1],
      'exams': [
        {
          'exam': {
            'id': 4,
            'name': 'Nested assessment',
            'exam_type': 'Unit',
            'is_published': true
          },
          'result': 'PaSs',
          'grade': {'grade': 'A', 'points': 10, 'passed': true},
          'total_obtained': 90,
          'total_max': 100,
          'subjects': [
            {
              'subject': {'name': 'Science'},
              'marks_obtained': 90,
              'max_marks': 100,
              'passed': true
            }
          ]
        },
        {
          'exam': 'Pending assessment',
          'published': true,
          'result': null,
          'subjects': []
        },
      ]
    };
    await http.runWithClient(() async {
      t.view.physicalSize = const Size(390, 900);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
        create: (_) => _Auth('owner'),
        child:
            MaterialApp(home: const TranscriptScreen(selectFirstStudent: true)),
      ));
      await t.pump();
      await t.pump(const Duration(milliseconds: 150));
      final select = find.byType(EduFlowSearchSelect<Map<String, dynamic>>);
      expect(select, findsOneWidget);
      await t.tap(select);
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      await t.tap(find.textContaining('New student').last);
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      oldResponse.complete(response({
        'student': students.first,
        'exams': [
          {'exam': 'Old exam', 'published': true}
        ]
      }));
      await t.pumpAndSettle();
      expect(find.widgetWithText(ModuleDirectoryRow, 'New student'),
          findsOneWidget);
      expect(find.text('Old exam'), findsNothing);
      expect(find.textContaining('{id:'), findsNothing);
      expect(
          t
              .widget<ModuleDirectoryRow>(
                  find.widgetWithText(ModuleDirectoryRow, 'Nested assessment'))
              .captionColor,
          Colors.green.shade800);
      expect(
          t
              .widget<ModuleDirectoryRow>(
                  find.widgetWithText(ModuleDirectoryRow, 'Pending assessment'))
              .captionColor,
          isNull);
      await t.tap(find.text('Nested assessment'));
      await t.pumpAndSettle();
      expect(find.text('1. Science'), findsOneWidget);
      expect(find.text('Marks 90 / 100 · Passed'), findsOneWidget);
      expect(find.text('Grade points'), findsOneWidget);
      expect(find.text('10'), findsOneWidget);
      expect(find.text('A'), findsOneWidget);
      expect(find.text('90 / 100'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
        () => MockClient((req) async {
              if (req.url.path.endsWith('/students')) return response(students);
              if (req.url.path.contains('/students/1/'))
                return oldResponse.future;
              return response(second);
            }));
  });
}
