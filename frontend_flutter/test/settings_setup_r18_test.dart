import 'dart:async';
import 'dart:convert';

import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/screens/settings_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/eduflow_spring_switch.dart';
import 'package:eduflow_app/widgets/eduflow_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

class _Auth extends AuthProvider {
  @override
  bool get isAuthenticated => true;
  @override
  bool hasPermission(String p) => true;

  @override
  List<CampusItem> get campuses => [
        CampusItem(id: 1, name: 'Main Campus', isMain: true),
        CampusItem(
            id: 2,
            name: 'Long East Community Campus',
            code: 'EC-01',
            isMain: false),
      ];
  @override
  int? get activeCampusId => 1;
}

http.Response _json(Object data, [int code = 200]) =>
    http.Response(jsonEncode(data), code,
        headers: {'content-type': 'application/json'});

class _Data {
  final years = <Map<String, dynamic>>[
    {
      'id': 1,
      'name': '2026–2027',
      'start_date': '2026-06-01',
      'end_date': '2027-05-31',
      'is_current': true,
    },
    {
      'id': 2,
      'name': '2025–2026',
      'start_date': '2025-06-01',
      'end_date': '2026-05-31',
      'is_current': false,
    },
  ];
  final shifts = <Map<String, dynamic>>[
    {
      'id': 1,
      'name': 'Morning',
      'code': 'AM',
      'shift_type': 'morning',
      'start_time': '09:00',
      'end_time': '15:00',
    },
    {
      'id': 2,
      'name': 'Afternoon',
      'code': 'PM',
      'shift_type': 'afternoon',
      'start_time': '12:00',
      'end_time': '18:00',
    },
  ];
  Map<String, dynamic> institution = {
    'attendance_mode': 'daily',
    'grading_scheme': 'letter',
    'fee_cycle': 'monthly',
    'academic_year_structure': 'two_term',
    'marks_visibility': 'after_publish',
  };
  bool mailEnabled = true;
  final writes = <http.Request>[];
  Completer<http.Response>? pending;
  bool deferWrites = false;

  Future<http.Response> call(http.Request req) async {
    final path = req.url.path;
    if (req.method != 'GET') {
      writes.add(req);
      if (deferWrites) {
        pending = Completer<http.Response>();
        return pending!.future;
      }
      final body = Map<String, dynamic>.from(jsonDecode(req.body) as Map);
      if (path.endsWith('/academic-years/1')) {
        years[0].addAll(body);
        return _json(years[0]);
      }
      if (path.endsWith('/shifts/1')) {
        shifts[0].addAll(body);
        return _json(shifts[0]);
      }
      if (path.endsWith('/institution-settings')) {
        institution.addAll(body);
        return _json(institution);
      }
      if (path.endsWith('/notification-matrix')) {
        mailEnabled = body['toggles']['attendance'] == true;
        return _json(matrix);
      }
    }
    if (path.endsWith('/academic-years')) return _json(years);
    if (path.endsWith('/shifts')) return _json(shifts);
    if (path.endsWith('/institution-settings')) return _json(institution);
    if (path.endsWith('/notification-matrix')) return _json(matrix);
    if (path.endsWith('/payments/status')) {
      return _json({'enabled': false, 'keys_configured': false});
    }
    return _json([]);
  }

  Map<String, dynamic> get matrix => {
        'actions': [
          {
            'key': 'attendance',
            'label': 'Attendance email',
            'template': 'attendance',
            'template_configured': true,
            'enabled': mailEnabled,
          },
        ],
      };
}

Future<void> _mount(WidgetTester t, double width, bool dark,
    {double scale = 1.3}) async {
  await t.binding.setSurfaceSize(Size(width, 800));
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(() {
    t.binding.setSurfaceSize(null);
    t.platformDispatcher.clearTextScaleFactorTestValue();
  });
  await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
    create: (_) => _Auth(),
    child: MaterialApp(
      theme: dark ? AppConstants.darkTheme : AppConstants.lightTheme,
      home: const SettingsScreen(),
    ),
  ));
  await t.pumpAndSettle();
}

Future<void> _tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.pumpAndSettle();
  await t.tap(f);
  await t.pumpAndSettle();
}

Finder _row(String key) => find.descendant(
    of: find.byKey(ValueKey(key)), matching: find.byType(ListTile));

void main() {
  testWidgets(
      'toast body passes taps to next action; close works; teardown clears timer',
      (t) async {
    var taps = 0;
    await t.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            appBar: AppBar(title: const Text('Test')),
            body: Builder(
                builder: (context) => Stack(children: [
                      Positioned(
                          top: 12,
                          right: 12,
                          child: TextButton(
                              onPressed: () => taps++,
                              child: const Text('Next'))),
                      Positioned(
                          top: 180,
                          left: 20,
                          child: TextButton(
                              onPressed: () => EduFlowToast.show(context,
                                  'A long status message that overlays the next action'),
                              child: const Text('Show toast'))),
                    ])))));
    await _tap(t, find.text('Show toast'));
    expect(find.textContaining('A long status message'), findsOneWidget);
    await _tap(t, find.text('Next'));
    expect(taps, 1);
    expect(find.textContaining('A long status message'), findsOneWidget);
    await _tap(t, find.byTooltip('Dismiss notification'));
    expect(find.textContaining('A long status message'), findsNothing);
    await _tap(t, find.text('Show toast'));
    expect(find.textContaining('A long status message'), findsOneWidget);
    // Teardown while the 3.2s timer is still running exercises lifecycle cleanup.
    await t.pumpWidget(const SizedBox.shrink());
    await t.pump();
    expect(t.takeException(), isNull);
  });

  for (final width in [320.0, 390.0, 1200.0]) {
    for (final dark in [false, true]) {
      testWidgets('actual setup record spacing and edit $width dark=$dark',
          (t) async {
        final data = _Data();
        await http.runWithClient(() async {
          await _mount(t, width, dark);
          await _tap(t, find.text('Academic setup'));
          for (final kind in ['year', 'shift', 'campus']) {
            final first = _row('academic-$kind-1');
            final second = _row('academic-$kind-2');
            await t.ensureVisible(second);
            await t.pumpAndSettle();
            expect(t.getTopLeft(second).dy - t.getBottomLeft(first).dy,
                greaterThanOrEqualTo(9),
                reason: '$kind cards do not touch');
            expect(t.takeException(), isNull);
          }

          await _tap(
              t,
              find.descendant(
                  of: _row('academic-year-1'),
                  matching: find.byType(PopupMenuButton<String>)));
          await _tap(t, find.text('Edit'));
          expect(find.text('Edit academic year'), findsOneWidget);
          final fields = find.byType(TextFormField);
          expect(fields, findsNWidgets(3));
          final name = find.descendant(
              of: fields.first, matching: find.byType(TextField));
          expect(t.widget<TextField>(name).readOnly, false);
          await t.enterText(fields.first, '2026/2027');
          t.testTextInput.hide();
          await t.pumpAndSettle();
          expect(
              t.getTopLeft(fields.at(1)).dy - t.getBottomLeft(fields.at(0)).dy,
              greaterThanOrEqualTo(12));
          await _tap(t, find.text('Save'));
          expect(data.writes.last.method, 'PUT');
          expect(data.writes.last.url.path, endsWith('/academic-years/1'));
          expect(jsonDecode(data.writes.last.body), {
            'name': '2026/2027',
            'start_date': '2026-06-01',
            'end_date': '2027-05-31',
            'is_current': true,
          });
          expect(find.text('2026/2027'), findsOneWidget);

          await _tap(
              t,
              find.descendant(
                  of: _row('academic-shift-1'),
                  matching: find.byType(PopupMenuButton<String>)));
          await _tap(t, find.text('Edit'));
          expect(find.text('Edit shift'), findsOneWidget);
          await t.enterText(find.byType(TextFormField).first, 'Early shift');
          t.testTextInput.hide();
          await t.pumpAndSettle();
          await _tap(t, find.text('Save'));
          expect(data.writes.last.url.path, endsWith('/shifts/1'));
          expect(jsonDecode(data.writes.last.body), {
            'name': 'Early shift',
            'code': 'AM',
            'shift_type': 'morning',
            'start_time': '09:00',
            'end_time': '15:00',
          });
          expect(find.text('Early shift'), findsOneWidget);
          expect(t.takeException(), isNull);
        }, () => MockClient(data.call));
      });
    }
  }

  testWidgets('read-only preferences edit instantly, save and roll back',
      (t) async {
    final data = _Data()..deferWrites = true;
    await http.runWithClient(() async {
      await _mount(t, 320, true);
      await _tap(t, find.text('Institution preferences'));
      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      await _tap(t, find.text('Edit'));
      final field = find.byWidgetPredicate((w) =>
          w is DropdownButtonFormField<String> &&
          w.key == const ValueKey('institution-attendance_mode-daily'));
      expect(field, findsOneWidget);
      expect(find.byType(DropdownButtonFormField<String>), findsNWidgets(5));
      await _tap(t, field);
      await _tap(t, find.text('Mark each period').last);
      expect(data.writes.last.method, 'PATCH');
      expect(jsonDecode(data.writes.last.body), {'attendance_mode': 'period'});
      expect(find.byKey(const ValueKey('institution-attendance_mode-period')),
          findsOneWidget);
      expect(find.text('Saving…'), findsWidgets);
      data.pending!.complete(_json({'detail': 'Request failed'}, 500));
      await t.pumpAndSettle();
      expect(field, findsOneWidget);
      await _tap(t, field);
      await _tap(t, find.text('Mark each period').last);
      data.institution['attendance_mode'] = 'period';
      data.pending!.complete(_json(data.institution));
      await t.pumpAndSettle();
      await _tap(t, find.text('Done'));
      expect(find.byType(DropdownButtonFormField<String>), findsNothing);
      expect(find.text('Mark each period'), findsOneWidget);
      expect(t.takeException(), isNull);
    }, () => MockClient(data.call));
  });

  testWidgets('email toggle responds before save, rollback and confirmed state',
      (t) async {
    final data = _Data()..deferWrites = true;
    await http.runWithClient(() async {
      await _mount(t, 390, false);
      await _tap(t, find.text('Email notifications'));
      expect(find.byType(EduFlowSpringSwitchTile), findsNothing);
      await _tap(t, find.text('Edit'));
      final toggle = find.byType(EduFlowSpringSwitchTile);
      expect(t.widget<EduFlowSpringSwitchTile>(toggle).value, true);
      await _tap(t, toggle);
      expect(t.widget<EduFlowSpringSwitchTile>(toggle).value, false);
      expect(t.widget<EduFlowSpringSwitchTile>(toggle).onChanged, isNull);
      expect(jsonDecode(data.writes.last.body), {
        'toggles': {'attendance': false}
      });
      data.pending!.complete(_json({'detail': 'Request failed'}, 500));
      await t.pumpAndSettle();
      expect(t.widget<EduFlowSpringSwitchTile>(toggle).value, true);
      await _tap(t, toggle);
      expect(t.widget<EduFlowSpringSwitchTile>(toggle).value, false);
      data.mailEnabled = false;
      data.pending!.complete(_json(data.matrix));
      await t.pumpAndSettle();
      expect(t.widget<EduFlowSpringSwitchTile>(toggle).value, false);
      expect(t.widget<EduFlowSpringSwitchTile>(toggle).onChanged, isNotNull);
      await _tap(t, find.text('Done'));
      expect(find.textContaining('Disabled · Template: attendance'),
          findsOneWidget);
      expect(t.takeException(), isNull);
    }, () => MockClient(data.call));
  });
}
