import 'dart:convert';

import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/screens/grade_scales_screen.dart';
import 'package:eduflow_app/main.dart';
import 'package:eduflow_app/state/hierarchy_provider.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import '../tool/design_preview.dart'
    show
        previewStressFixtureResponse,
        previewStressHierarchyProvider,
        previewStressReset,
        previewStressUseRole;
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/eduflow_form_sheet.dart';
import 'package:eduflow_app/widgets/service_directory_controls.dart';
import 'package:eduflow_app/widgets/student_form_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

class _Auth extends AuthProvider {
  _Auth(this.permissions);
  final Set<String> permissions;

  @override
  bool hasPermission(String permission) => permissions.contains(permission);
}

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

Map<String, dynamic> _sample() => {
      'id': 1,
      'name': 'Sample school scale',
      'board': 'CBSE',
      'is_default': true,
      'pass_percent': 35,
      'bands': [
        {'grade': 'A', 'min_percent': 80, 'max_percent': 100, 'points': 10},
        {'grade': 'B', 'min_percent': 60, 'max_percent': 79.99, 'points': 8},
        {'grade': 'C', 'min_percent': 35, 'max_percent': 59.99, 'points': 6},
        {'grade': 'F', 'min_percent': 0, 'max_percent': 34.99, 'points': 0},
      ]
    };

Map<String, dynamic> _second() => {
      'id': 2,
      'name': 'Alternative international grading scale for senior school',
      'description': 'International board',
      'pass_percent': 40,
      'is_default': false,
      'bands': [
        {'grade': 'P', 'min_percent': 40, 'max_percent': 100},
      ],
    };

http.Response _json(Object data) => http.Response(jsonEncode(data), 200,
    headers: {'content-type': 'application/json'});

class _ScaleApi {
  final requests = <http.Request>[];
  final scales = <Map<String, dynamic>>[_sample(), _second()];
  int nextId = 3;

  Future<http.Response> call(http.Request request) async {
    requests.add(request);
    final path = request.url.path;
    if (path.endsWith('/grade-scales/default/grade')) {
      final raw = request.url.queryParameters['percentage']!;
      final percentage = num.parse(raw);
      return _json({
        'percentage': percentage,
        'grade': percentage >= 80 ? 'A' : 'F',
        'passed': percentage >= 80,
      });
    }
    if (request.method == 'GET' && path.endsWith('/grade-scales')) {
      return _json(scales);
    }
    if (request.method == 'POST' && path.endsWith('/grade-scales')) {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final scale = {'id': nextId++, 'is_default': false, ...body};
      scales.add(scale);
      return _json(scale);
    }
    if (request.method == 'PUT' && path.contains('/grade-scales/')) {
      final id = int.parse(path.split('/').last);
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final index = scales.indexWhere((s) => s['id'] == id);
      scales[index] = {...scales[index], ...body};
      return _json(scales[index]);
    }
    if (request.method == 'DELETE' && path.contains('/grade-scales/')) {
      final id = int.parse(path.split('/').last);
      scales.removeWhere((s) => s['id'] == id);
      return _json({'success': true});
    }
    throw StateError('Unexpected request: ${request.method} ${request.url}');
  }

  List<http.Request> get writes =>
      requests.where((request) => request.method != 'GET').toList();
}

final _search = find.descendant(
    of: find.byType(ServiceDirectorySearch), matching: find.byType(TextField));
const _percentageKey = ValueKey('grade-scale-percentage-input');
const _buttonKey = ValueKey('grade-scale-check-button');
final _actions = find.descendant(
    of: find.byKey(const ValueKey('grade-scale-row-1')),
    matching: find.byTooltip('Scale actions'));

Future<void> _mount(WidgetTester t,
    {required double width,
    required Brightness brightness,
    Set<String> permissions = const {'exams.manage'},
    double textScale = 1}) async {
  t.view.physicalSize = Size(width, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
    create: (_) => _Auth(permissions),
    child: MaterialApp(
      theme: brightness == Brightness.dark
          ? AppConstants.darkTheme
          : AppConstants.lightTheme,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: true,
        ),
        child: child!,
      ),
      home: const GradeScalesScreen(),
    ),
  ));
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Future<void> _searchFor(WidgetTester t, String query) async {
  await t.enterText(_search, query);
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

void main() {
  for (final width in [320.0, 390.0, 1200.0]) {
    for (final brightness in Brightness.values) {
      testWidgets(
          'grade directory compact, search first, lookup, detail and right menu at $width $brightness',
          (t) async {
        final api = _ScaleApi();
        await http.runWithClient(() async {
          await _mount(t,
              width: width,
              brightness: brightness,
              textScale: width == 320 ? 1.3 : 1);
          final input = find.byKey(_percentageKey);
          final check = find.byKey(_buttonKey);
          final scale = find.text('Sample school scale');
          final actions = _actions;
          expect(find.byType(ServiceRecordTile), findsNWidgets(2));
          expect(t.getTopLeft(_search).dy, lessThan(t.getTopLeft(input).dy));
          expect(t.getTopLeft(_search).dy, lessThan(t.getTopLeft(check).dy));
          expect(
              t.getTopLeft(scale).dy, greaterThan(t.getBottomRight(check).dy));
          expect(t.getCenter(actions).dx, greaterThan(t.getCenter(scale).dx));
          expect(
              t.getTopLeft(actions).dy, lessThan(t.getBottomRight(scale).dy));
          expect(t.getSize(actions).width, greaterThanOrEqualTo(44));
          expect(find.text('Default'), findsNothing);
          expect(find.textContaining('80–100%'), findsNothing);
          expect(find.text('CBSE'), findsNothing);

          await _searchFor(t, 'international board');
          expect(scale, findsNothing);
          expect(find.textContaining('Alternative international grading'),
              findsOneWidget);
          await _searchFor(t, 'no such scale');
          expect(find.byType(ServiceDirectoryEmpty), findsOneWidget);
          await _searchFor(t, 'sample school');
          expect(scale, findsOneWidget);

          await t.enterText(input, '84.5');
          await t.pumpAndSettle();
          await t.tap(check);
          await t.pumpAndSettle();
          expect(find.text('84.5% → A · pass'), findsOneWidget);
          expect(api.requests.last.url.queryParameters['percentage'], '84.5');
          expect(api.writes, isEmpty);

          await t.tap(scale);
          await t.pumpAndSettle();
          expect(find.text('Grade scale details'), findsOneWidget);
          expect(find.text('Board'), findsOneWidget);
          expect(find.text('CBSE'), findsOneWidget);
          expect(find.text('Pass mark'), findsOneWidget);
          expect(find.text('35%'), findsOneWidget);
          expect(find.text('Default scale'), findsOneWidget);
          expect(find.text('Yes'), findsOneWidget);
          expect(find.text('Grading bands'), findsOneWidget);
          expect(find.textContaining('A · 80–100% · 10 pt'), findsOneWidget);
          expect(find.textContaining('F · 0–34.99% · 0 pt'), findsOneWidget);
          expect(find.byTooltip('Edit record'), findsOneWidget);
          expect(find.byTooltip('Delete record'), findsOneWidget);
          expect(t.takeException(), isNull);
          expect(api.writes, isEmpty);

          await t.pageBack();
          await t.pumpAndSettle();
          expect(scale, findsOneWidget);
          expect(
              t.widget<TextField>(_search).controller!.text, 'sample school');
          await t.tap(actions);
          await t.pumpAndSettle();
          expect(find.text('Edit'), findsOneWidget);
          expect(find.text('Delete'), findsOneWidget);
          expect(find.text('Grade scale details'), findsNothing);
          expect(find.text('View details'), findsOneWidget);
          await t.tap(find.text('View details'));
          await t.pumpAndSettle();
          expect(find.text('Grade scale details'), findsOneWidget);
          expect(t.takeException(), isNull);
        }, () => MockClient(api.call));
      });
    }
  }

  testWidgets(
      'grade scale edit/create/delete use original API and protected form',
      (t) async {
    final api = _ScaleApi();
    await http.runWithClient(() async {
      await _mount(t, width: 320, brightness: Brightness.dark, textScale: 1.3);
      await t.tap(_actions);
      await t.pumpAndSettle();
      await t.tap(find.text('Edit'));
      await t.pumpAndSettle();
      expect(find.byType(EduFlowFormSheet), findsOneWidget);
      expect(find.text('Edit grade scale'), findsOneWidget);
      final nameField = find.byKey(const ValueKey('grade-scale-form-name'));
      expect(find.text('Sample school scale'), findsWidgets);
      await t.enterText(nameField, 'Updated scale');
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(find.text('Updated scale'), findsOneWidget);
      expect(api.writes.single.method, 'PUT');
      expect(api.writes.single.url.path, endsWith('/grade-scales/1'));
      final payload = jsonDecode(api.writes.single.body) as Map;
      expect(payload['name'], 'Updated scale');
      expect(payload['board'], 'CBSE');
      expect(payload['pass_percent'], 35.0);
      expect((payload['bands'] as List).length, 4);

      await t.tap(find.text('Add scale'));
      await t.pumpAndSettle();
      expect(find.byType(EduFlowFormSheet), findsOneWidget);
      expect(find.text('Add grade scale'), findsOneWidget);
      await t.enterText(nameField, 'New grading scale');
      await t.pumpAndSettle();
      final submit = find.widgetWithText(FilledButton, 'Add scale').last;
      await t.tap(submit);
      await t.pumpAndSettle();
      expect(api.writes.last.method, 'POST');
      expect(api.writes.last.url.path, endsWith('/grade-scales'));
      expect(api.scales.last['name'], 'New grading scale');

      await t.tap(find.text('Updated scale'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Delete record'));
      await t.pumpAndSettle();
      expect(find.text('Delete this scale?'), findsOneWidget);
      expect(api.writes, hasLength(2));
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(api.writes, hasLength(2));
      expect(find.text('Grade scale details'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      await t.tap(_actions);
      await t.pumpAndSettle();
      await t.tap(find.text('Delete'));
      await t.pumpAndSettle();
      expect(find.text('Delete this scale?'), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, 'Delete'));
      await t.pumpAndSettle();
      expect(api.writes.last.method, 'DELETE');
      expect(api.writes.last.url.path, endsWith('/grade-scales/1'));
      expect(find.text('Updated scale'), findsNothing);
      expect(t.takeException(), isNull);
    }, () => MockClient(api.call));
  });

  testWidgets('invalid percentage clears stale lookup and is not submitted',
      (t) async {
    final api = _ScaleApi();
    await http.runWithClient(() async {
      await _mount(t, width: 390, brightness: Brightness.light);
      final input = find.byKey(_percentageKey), button = find.byKey(_buttonKey);
      await t.enterText(input, '84.5');
      await t.pumpAndSettle();
      await t.tap(button);
      await t.pumpAndSettle();
      expect(find.text('84.5% → A · pass'), findsOneWidget);
      final requestCount = api.requests.length;
      await t.enterText(input, '105');
      await t.pumpAndSettle();
      expect(find.text('84.5% → A · pass'), findsNothing);
      expect(find.text('Enter a percentage from 0 to 100'), findsOneWidget);
      expect(t.widget<FilledButton>(button).onPressed, isNull);
      expect(api.requests.length, requestCount);
      await t.enterText(input, '100');
      await t.pumpAndSettle();
      expect(t.widget<FilledButton>(button).onPressed, isNotNull);
    }, () => MockClient(api.call));
  });

  testWidgets('read-only scale row opens details but never offers writes',
      (t) async {
    final api = _ScaleApi();
    await http.runWithClient(() async {
      await _mount(t,
          width: 390,
          brightness: Brightness.light,
          permissions: const {'exams.view'});
      expect(_actions, findsOneWidget);
      expect(find.text('Add scale'), findsNothing);
      await t.tap(_actions);
      await t.pumpAndSettle();
      expect(find.text('View details'), findsOneWidget);
      expect(find.text('Edit'), findsNothing);
      expect(find.text('Delete'), findsNothing);
      await t.tap(find.text('View details'));
      await t.pumpAndSettle();
      expect(find.text('Grade scale details'), findsOneWidget);
      expect(find.textContaining('A · 80–100% · 10 pt'), findsOneWidget);
      expect(find.byTooltip('Edit record'), findsNothing);
      expect(find.byTooltip('Delete record'), findsNothing);
      expect(api.writes, isEmpty);
      expect(api.requests, hasLength(1));
      expect(t.takeException(), isNull);
    }, () => MockClient(api.call));
  });
  testWidgets('short and empty grade directory pull reloads its real endpoint',
      (t) async {
    final api = _ScaleApi();
    await http.runWithClient(() async {
      await _mount(t, width: 390, brightness: Brightness.light);
      final scroll = find.byKey(const ValueKey('grade-scale-directory-scroll'));
      final initial = api.requests.length;
      await t.dragFrom(
          t.getCenter(find.text('Sample school scale')), const Offset(0, 150));
      await t.pumpAndSettle();
      expect(api.requests.length, initial + 1);
      expect(api.requests.last.url.path, endsWith('/grade-scales'));
      api.scales.clear();
      await t.dragFrom(
          t.getCenter(find.text('Sample school scale')), const Offset(0, 150));
      await t.pumpAndSettle();
      expect(find.text('No grade scale yet'), findsOneWidget);
      expect(api.requests.length, initial + 2);
      api.scales.add(_sample());
      await t.dragFrom(t.getCenter(scroll), const Offset(0, 150));
      await t.pumpAndSettle();
      expect(find.text('Sample school scale'), findsOneWidget);
      expect(api.requests.length, initial + 3);
      expect(api.writes, isEmpty);
      expect(t.takeException(), isNull);
    }, () => MockClient(api.call));
  });
  for (final width in [320.0, 390.0]) {
    testWidgets('actual side menu grade scale opens sample record at $width',
        (t) async {
      previewStressReset();
      previewStressUseRole('owner');
      addTearDown(previewStressReset);
      t.view.physicalSize = Size(width, 840);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final scaleRequests = <http.Request>[];
      await http.runWithClient(() async {
        await t.pumpWidget(MultiProvider(
          providers: [
            ChangeNotifierProvider<AuthProvider>(create: (_) => _Owner()),
            ChangeNotifierProvider<HierarchyProvider>(
                create: (_) => previewStressHierarchyProvider()),
          ],
          child: MaterialApp(
            theme:
                width == 320 ? AppConstants.lightTheme : AppConstants.darkTheme,
            builder: (c, child) => MediaQuery(
                data: MediaQuery.of(c).copyWith(
                    disableAnimations: true,
                    textScaler: TextScaler.linear(width == 320 ? 1.3 : 1)),
                child: child!),
            home: const MainNavigationHub(previewSampleData: true),
          ),
        ));
        await t.pumpAndSettle();
        final index =
            AppShell.destinations.indexWhere((d) => d.title == 'Grade scales');
        expect(index, greaterThanOrEqualTo(0));
        await t.tap(find.byTooltip('Open navigation menu'));
        await t.pumpAndSettle();
        final target = find.byKey(ValueKey('sidebar-destination-$index'));
        await t.ensureVisible(target);
        await t.pumpAndSettle();
        await t.tap(target);
        await t.pump(const Duration(milliseconds: 500));
        await t.pump(const Duration(milliseconds: 500));
        expect(find.byType(GradeScalesScreen), findsOneWidget);
        expect(find.text('Sample school scale'), findsOneWidget);
        expect(find.text('Grading bands and percentage lookup'), findsNothing);
        expect(find.byKey(const ValueKey('route-navbar')), findsOneWidget);
        final headerRect =
            t.getRect(find.byKey(const ValueKey('route-navbar')));
        final searchRect = t.getRect(find.byType(ServiceDirectorySearch));
        expect(searchRect.top - headerRect.bottom, inInclusiveRange(0, 20));
        expect(searchRect.bottom,
            lessThan(t.getTopLeft(find.byKey(_percentageKey)).dy));
        expect(scaleRequests, hasLength(1));
        await t.dragFrom(t.getCenter(find.text('Sample school scale')),
            const Offset(0, 140));
        await t.pumpAndSettle();
        expect(scaleRequests, hasLength(2));
        await t.tap(find.text('Sample school scale'));
        await t.pumpAndSettle();
        expect(find.text('Grade scale details'), findsOneWidget);
        expect(find.text('CBSE'), findsOneWidget);
        expect(find.textContaining('A · 80–100% · 10 pt'), findsOneWidget);
        await t.pageBack();
        await t.pumpAndSettle();
        expect(find.byType(GradeScalesScreen), findsOneWidget);
        expect(t.takeException(), isNull);
        await t.pumpWidget(const SizedBox.shrink());
        await t.pump(const Duration(seconds: 1));
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async {
                if (r.url.path.endsWith('/grade-scales')) scaleRequests.add(r);
                return previewStressFixtureResponse(r);
              }));
    });
  }
  testWidgets(
      'grade form marks only mandatory fields and validates inline without sending invalid payloads',
      (t) async {
    final api = _ScaleApi();
    await http.runWithClient(() async {
      await _mount(t, width: 320, brightness: Brightness.light, textScale: 1.3);
      await t.tap(find.text('Add scale'));
      await t.pumpAndSettle();
      final labels = t
          .widgetList<StudentFormLabel>(find.byType(StudentFormLabel))
          .toList();
      expect(
          labels
              .where((label) => label.required)
              .map((label) => label.text)
              .toSet(),
          {'Scale name', 'Pass %', 'From %', 'To %', 'Grade'});
      expect(
          labels.any((label) =>
              label.required &&
              ['Board (optional)', 'Points'].contains(label.text)),
          isFalse);
      final input = find.byKey(const ValueKey('grade-scale-form-name'));
      await t.enterText(input, ' ');
      await t.pumpAndSettle();
      expect(find.text('Enter a name'), findsOneWidget);
      await t.enterText(input, 'Inline validation demo');
      await t.pumpAndSettle();
      expect(find.text('Enter a name'), findsNothing);
      final pass = find.byKey(const ValueKey('grade-scale-form-pass'));
      await t.ensureVisible(pass);
      await t.enterText(pass, '101');
      await t.pumpAndSettle();
      expect(find.text('Enter 0 to 100'), findsOneWidget);
      await t.enterText(pass, '35');
      await t.pumpAndSettle();
      final points = find.widgetWithText(TextFormField, 'Points').first;
      await t.ensureVisible(points);
      await t.enterText(points, 'not numeric');
      await t.pumpAndSettle();
      expect(find.text('Enter a number'), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, 'Add scale').last);
      await t.pumpAndSettle();
      expect(api.writes, isEmpty);
      await t.ensureVisible(points);
      await t.enterText(points, '');
      await t.pumpAndSettle();
      expect(find.text('Enter a number'), findsNothing);
      await t.tap(find.widgetWithText(FilledButton, 'Add scale').last);
      await t.pumpAndSettle();
      expect(api.writes, hasLength(1));
      final payload = jsonDecode(api.writes.single.body) as Map;
      expect(payload['board'], isNull);
      expect((payload['bands'] as List).first.containsKey('points'), isFalse);
      expect(t.takeException(), isNull);
    }, () => MockClient(api.call));
  });
}
