import 'package:eduflow_app/widgets/module_directory_row.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/screens/student_services_screen.dart';
import 'package:eduflow_app/screens/communications_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/state/hierarchy_provider.dart';
import 'package:eduflow_app/widgets/eduflow_paginator.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_ui_components.dart';

const _count = 123;
String _n(int i) => (i + 1).toString().padLeft(3, '0');

class _Auth extends AuthProvider {
  @override
  bool get isAuthenticated => true;
  @override
  UserProfile? get user => UserProfile(
      id: 1,
      email: 'test@example.invalid',
      fullName: 'Example Owner',
      userType: 'owner',
      roleKey: 'owner',
      roleName: 'Owner',
      permissions: []);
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
  bool hasPermission(String _) => true;
  @override
  List<CampusItem> get campuses => List.generate(_count,
      (i) => CampusItem(id: i + 1, name: 'Branch ${_n(i)}', isMain: i == 0));
}

class _Hierarchy extends HierarchyProvider {
  @override
  Future<void> ensureLocalLoaded() async {}
  @override
  List<Map<String, dynamic>> get issuedCredentials => List.generate(
      _count,
      (i) => {
            'student_name': 'Local Student ${_n(i)}',
            'type': 'id_card',
            'serial': 'LOCAL-${_n(i)}'
          });
  @override
  List<Map<String, dynamic>> get sportsRosters => List.generate(
      _count,
      (i) => {
            'student_name': 'Athlete ${_n(i)}',
            'sport': 'Cricket',
            'role': 'Player'
          });
  @override
  List<Map<String, dynamic>> get sportsMatches => List.generate(
      _count,
      (i) => {
            'title': 'Match ${_n(i)}',
            'date_label': 'Friday',
            'venue': 'Ground'
          });
  @override
  List<Map<String, dynamic>> get peSessions => List.generate(
      _count,
      (i) => {
            'activity': 'PE Activity ${_n(i)}',
            'schedule': 'Monday',
            'coach': 'Coach'
          });
  @override
  List<Map<String, dynamic>> get clubEnrollments => List.generate(
      _count,
      (i) => {
            'student_name': 'Member ${_n(i)}',
            'club': 'Robotics',
            'achievement': 'Member'
          });
  @override
  List<Map<String, dynamic>> get clubEvents => List.generate(
      _count,
      (i) => {
            'title': 'Club Event ${_n(i)}',
            'club': 'Robotics',
            'date_label': 'Friday'
          });
}

dynamic _fixture(String path) {
  if (path.endsWith('/students'))
    return [
      {
        'id': 1,
        'full_name': 'Student with marks',
        'class_id': 1,
        'class_name': 'Grade 8 A'
      },
      {
        'id': 2,
        'full_name': 'Student without marks',
        'class_id': 1,
        'class_name': 'Grade 8 A'
      },
    ];
  if (path.endsWith('/classes'))
    return [
      {'id': 1, 'name': 'Grade 8', 'section': 'A'}
    ];
  if (path.endsWith('/exams'))
    return [
      {'id': 1, 'name': 'Exam Cycle'}
    ];
  if (path.endsWith('/grades'))
    return List.generate(
        _count,
        (i) => {
              'student_id': 1,
              'subject_name': 'Subject ${_n(i)}',
              'marks_obtained': 95,
              'grade_letter': 'A'
            });
  if (path.endsWith('/certificates'))
    return List.generate(
        _count,
        (i) => {
              'id': i + 1,
              'recipient_name': 'Credential ${_n(i)}',
              'certificate_type': 'transfer_certificate',
              'certificate_number': 'CERT-${_n(i)}',
              'verification_code': 'VERIFY-${_n(i)}',
              'status': 'valid'
            });
  if (path.endsWith('/communications/logs'))
    return List.generate(
        _count,
        (i) => {
              'id': i + 1,
              'channel': 'email',
              'category': 'fees',
              'recipient_target': 'Parent ${_n(i)}',
              'message_preview': 'Dispatch ${_n(i)}',
              'status': 'sent'
            });
  if (path.endsWith('/communications/campaigns'))
    return List.generate(
        _count,
        (i) => {
              'id': i + 1,
              'name': 'Campaign ${_n(i)}',
              'status': 'active',
              'channel': 'sms',
              'calling_hours_start': '08:00',
              'calling_hours_end': '16:00',
              'max_retries': 2
            });
  if (path.endsWith('/communications/opt-out'))
    return List.generate(
        _count,
        (i) => {
              'id': i + 1,
              'target': 'Contact ${_n(i)}',
              'channel': 'all',
              'reason': 'Opted out'
            });
  if (path.endsWith('/communications/categories'))
    return {'categories': {}, 'presets': []};
  return [];
}

Future<void> _tab(WidgetTester t, String label) async {
  final tabs = find.byType(EduFlowFilterTabs<int>);
  final target = find.descendant(of: tabs, matching: find.text(label));
  await t.ensureVisible(target);
  await t.pumpAndSettle();
  await t.tap(target);
  await t.pumpAndSettle();
}

Future<void> _jumpLast(
    WidgetTester t, Finder pager, String first, String last) async {
  expect(find.text(first), findsOneWidget);
  expect(find.text(last), findsNothing);
  final jump = find.descendant(
      of: pager, matching: find.byKey(const ValueKey('pagination-open-jump')));
  await t.ensureVisible(jump);
  await t.pumpAndSettle();
  await t.tap(jump);
  await t.pumpAndSettle();
  await t.enterText(find.byKey(const ValueKey('pagination-page-input')), '13');
  await t.pumpAndSettle();
  await t.tap(find.widgetWithText(FilledButton, 'Go'));
  await t.pumpAndSettle();
  expect(find.text(last), findsOneWidget);
  expect(find.text(first), findsNothing);
  expect(t.takeException(), isNull);
}

Finder _pager(String key) => find.descendant(
    of: find.byKey(ValueKey(key)), matching: find.byType(EduFlowPaginator));

void main() {
  testWidgets(
      'Sports and clubs find real records and require intentional create inputs',
      (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final writes = <String>[];
    await http.runWithClient(() async {
      await t.pumpWidget(MultiProvider(providers: [
        ChangeNotifierProvider<AuthProvider>(create: (_) => _Auth()),
        ChangeNotifierProvider<HierarchyProvider>(create: (_) => _Hierarchy()),
      ], child: const MaterialApp(home: StudentServicesScreen())));
      await t.pumpAndSettle();
      await _tab(t, 'Sports & Athletics');
      final search = find.descendant(
        of: find.byKey(const ValueKey('activity-search-Team Rosters')),
        matching: find.byType(TextField),
      );
      await t.ensureVisible(search);
      await t.enterText(search, 'Athlete 123');
      await t.pumpAndSettle();
      final row = find.descendant(
          of: find.byType(ModuleDirectoryRow),
          matching: find.text('Athlete 123'));
      expect(row, findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(ModuleDirectoryRow),
              matching: find.text('Athlete 001')),
          findsNothing);
      await t.ensureVisible(row);
      await t.tap(row);
      await t.pumpAndSettle();
      expect(find.text('Player details'), findsOneWidget);
      expect(find.text('Squad role'), findsOneWidget);
      expect(find.text('Saved on this device'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      final addPlayer = find.text('Add Player');
      await t.ensureVisible(addPlayer);
      await t.tap(addPlayer);
      await t.pumpAndSettle();
      final save = find.widgetWithText(FilledButton, 'Save');
      expect(t.widget<FilledButton>(save).onPressed, isNull);
      expect(find.text('Varsity Squad'), findsNothing);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      final addMatch = find.text('Add Match');
      await t.ensureVisible(addMatch);
      await t.tap(addMatch);
      await t.pumpAndSettle();
      expect(
          t
              .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Save Fixture'))
              .onPressed,
          isNull);
      expect(find.text('Inter-Campus Cricket Cup'), findsNothing);
      expect(find.text('Choose date *'), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      await _tab(t, 'Clubs & Awards');
      final memberSearch = find.descendant(
        of: find.byKey(const ValueKey(
            'activity-search-Club Memberships & Student Honors')),
        matching: find.byType(TextField),
      );
      await t.ensureVisible(memberSearch);
      await t.enterText(memberSearch, 'Member 123');
      await t.pumpAndSettle();
      expect(find.text('Member 123 · Robotics'), findsOneWidget);
      expect(find.text('Member 001 · Robotics'), findsNothing);
      final enroll = find.text('Enroll');
      await t.ensureVisible(enroll);
      await t.tap(enroll);
      await t.pumpAndSettle();
      expect(
          t
              .widget<FilledButton>(find.widgetWithText(FilledButton, 'Save'))
              .onPressed,
          isNull);
      expect(find.text('Honor Roll · Active Member'), findsNothing);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(writes, isEmpty);
    },
        () => MockClient((req) async {
              if (req.method != 'GET') writes.add(req.url.path);
              return http.Response(jsonEncode(_fixture(req.url.path)), 200,
                  headers: {'content-type': 'application/json'});
            }));
  });
  for (final width in [320.0, 1200.0]) {
    testWidgets('123 records in each student service section at $width',
        (t) async {
      t.view.physicalSize = Size(width, 860);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final mutations = <String>[];
      await http.runWithClient(() async {
        await t.pumpWidget(MultiProvider(
            providers: [
              ChangeNotifierProvider<AuthProvider>(create: (_) => _Auth()),
              ChangeNotifierProvider<HierarchyProvider>(
                  create: (_) => _Hierarchy()),
            ],
            child: MaterialApp(
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(1.3)),
                child: child!,
              ),
              home: const StudentServicesScreen(),
            )));
        await t.pumpAndSettle();
        await t.tap(find.text('Student with marks'));
        await t.pumpAndSettle();
        await _tab(t, 'Reports & Analytics');
        await _jumpLast(t, _pager('student-service-branches'),
            'Branch 001 (Main Branch)', 'Branch 123');
        await _jumpLast(t, _pager('student-service-transcript-1-1'),
            'Subject 001', 'Subject 123');
        await _tab(t, 'Certifications');
        await _jumpLast(t, _pager('student-service-server-credentials'),
            'CERT-001', 'CERT-123');
        final server =
            find.byKey(const ValueKey('student-service-server-credentials'));
        final lastCredential =
            find.descendant(of: server, matching: find.text('CERT-123'));
        await t.ensureVisible(lastCredential);
        await t.pumpAndSettle();
        await t.tap(lastCredential);
        await t.pumpAndSettle();
        final revoke = find.text('Revoke').last;
        await t.ensureVisible(revoke);
        await t.tap(revoke);
        await t.pumpAndSettle();
        expect(find.text('Revoke credential?'), findsOneWidget);
        await t.tap(find.text('Revoke').last);
        await t.pumpAndSettle();
        expect(mutations.single, endsWith('/certificates/123/revoke'));
        await _jumpLast(t, _pager('student-service-local-credentials-'),
            'LOCAL-001', 'LOCAL-123');
        await _tab(t, 'Sports & Athletics');
        await _jumpLast(t, _pager('student-service-Team Rosters'),
            'Athlete 001', 'Athlete 123');
        await _jumpLast(
            t,
            _pager('student-service-Match & Tournament Schedules'),
            'Match 001',
            'Match 123');
        await _jumpLast(
            t,
            _pager('student-service-Coaching & Physical Education (PE)'),
            'PE Activity 001',
            'PE Activity 123');
        await _tab(t, 'Clubs & Awards');
        await _jumpLast(
            t,
            _pager('student-service-Club Memberships & Student Honors'),
            'Member 001 · Robotics',
            'Member 123 · Robotics');
        await _jumpLast(
            t,
            _pager('student-service-Upcoming Club Events & Competitions'),
            'Club Event 001',
            'Club Event 123');
        await _tab(t, 'Registration & KYC');
        final back = find.text('All students');
        await t.ensureVisible(back);
        await t.pumpAndSettle();
        await t.tap(back);
        await t.pumpAndSettle();
        await t.tap(find.text('Student without marks'));
        await t.pumpAndSettle();
        await _tab(t, 'Reports & Analytics');
        expect(
            find.text(
                'No published marks recorded for this examination cycle yet.'),
            findsOneWidget);
        expect(find.text('Subject 001'), findsNothing);
        expect(t.takeException(), isNull);
      },
          () => MockClient((req) async {
                if (req.method == 'POST') mutations.add(req.url.path);
                return http.Response(
                    jsonEncode(
                        req.method == 'POST' ? {} : _fixture(req.url.path)),
                    200,
                    headers: {'content-type': 'application/json'});
              }));
    });
    testWidgets('123 communications campaigns, DND, and logs at $width',
        (t) async {
      t.view.physicalSize = Size(width, 860);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await http.runWithClient(() async {
        await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
          create: (_) => _Auth(),
          child: const MaterialApp(home: CommunicationsScreen()),
        ));
        await t.pumpAndSettle();
        await _tab(t, 'Delivery Logs');
        await _jumpLast(
            t, find.byType(EduFlowPaginator), 'Parent 001', 'Parent 123');
        await _tab(t, 'Campaigns');
        await _jumpLast(t, find.byType(EduFlowPaginator).first, 'Campaign 001',
            'Campaign 123');
        await _tab(t, 'Opt-outs');
        await _jumpLast(
            t, find.byType(EduFlowPaginator), 'Contact 001', 'Contact 123');
        expect(t.takeException(), isNull);
      },
          () => MockClient((req) async => http.Response(
              jsonEncode(_fixture(req.url.path)), 200,
              headers: {'content-type': 'application/json'})));
    });
  }
}
