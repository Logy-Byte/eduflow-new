import 'package:eduflow_app/widgets/student_form_controls.dart';
import 'package:eduflow_app/widgets/eduflow_spring_switch.dart';
import 'dart:convert';

import 'package:eduflow_app/screens/health_records_screen.dart';
import 'package:eduflow_app/screens/inventory_screen.dart';
import 'package:eduflow_app/screens/revaluations_screen.dart';
import 'package:eduflow_app/screens/achievements_screen.dart';
import 'package:eduflow_app/screens/attendance_corrections_screen.dart';
import 'package:eduflow_app/widgets/transport_forms.dart';
import 'package:eduflow_app/widgets/hostel_forms.dart';
import 'package:eduflow_app/widgets/transport_live_board.dart';
import 'package:eduflow_app/widgets/eduflow_form_sheet.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/grade_scale_form.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

class _ServicesAuth extends AuthProvider {
  @override
  bool hasPermission(String permission) => true;
}

const _student = {
  'id': 17,
  'full_name': 'Service student',
  'class_name': 'Class 10'
};

Future<void> _mount(
    WidgetTester t, double width, Brightness brightness, Widget child) async {
  t.view.physicalSize = Size(width, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
    create: (_) => _ServicesAuth(),
    child: MaterialApp(theme: ThemeData(brightness: brightness), home: child),
  ));
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Future<void> _pick(WidgetTester t, Finder field, String value) async {
  await t.ensureVisible(field);
  await t.tap(field);
  await t.pumpAndSettle();
  expect(find.byKey(const ValueKey('eduflow-select-search')), findsOneWidget);
  await t.enterText(find.byKey(const ValueKey('eduflow-select-search')), value);
  await t.pumpAndSettle();
  await t.tap(find.text(value).last);
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

http.Response _json(Object object) => http.Response(jsonEncode(object), 200,
    headers: {'content-type': 'application/json'});

final _form = find.byType(EduFlowFormSheet);
Finder _formAction(String label) => find.descendant(
    of: _form, matching: find.widgetWithText(FilledButton, label));
Finder _formField(String label) => find.descendant(
    of: _form,
    matching: find.ancestor(
        of: find
            .byWidgetPredicate((w) => w is StudentFormLabel && w.text == label),
        matching: find.byType(TextFormField)));

void _expectForm(WidgetTester t, double width) {
  final desktop = width >= eduFlowDesktopDialogBreakpoint;
  expect(_form, findsOneWidget);
  expect(find.byType(BottomSheet), desktop ? findsNothing : findsOneWidget);
  expect(find.byKey(const ValueKey('eduflow-centered-modal')),
      desktop ? findsOneWidget : findsNothing);
  final rect = t.getRect(find.byKey(const ValueKey('eduflow-form-surface')));
  expect(rect.center.dx, closeTo(width / 2, 1));
  expect(rect.left, greaterThanOrEqualTo(0));
  expect(rect.right, lessThanOrEqualTo(width));
  if (desktop) {
    expect(rect.center.dy, closeTo(450, 1));
    expect(rect.width, lessThanOrEqualTo(eduFlowDesktopDialogMaxWidth));
    expect(rect.bottom, lessThan(900));
  } else {
    expect(rect.bottom, closeTo(900, 1));
  }
  expect(t.takeException(), isNull);
}

Future<void> _enter(WidgetTester t, Finder field, String value) async {
  await t.ensureVisible(field);
  await t.enterText(field, value);
  await t.pumpAndSettle();
}

Future<void> _submit(WidgetTester t, String label) async {
  final action = _formAction(label);
  expect(t.widget<FilledButton>(action).onPressed, isNotNull,
      reason: 'The valid form must enable the primary action');
  await t.ensureVisible(action);
  await t.pumpAndSettle();
  await t.tap(action);
  await t.pumpAndSettle();
}

void main() {
  for (final width in [320.0, 390.0, 1200.0]) {
    for (final brightness in Brightness.values) {
      testWidgets(
          'health records: select, validate and save adaptive form at $width $brightness',
          (t) async {
        final posted = <Map<String, dynamic>>[];
        await http.runWithClient(() async {
          await _mount(t, width, brightness, const HealthRecordsScreen());
          expect(find.text('Clinic checkup'), findsNothing);
          await t.tap(find.text('Service student'));
          await t.pumpAndSettle();
          expect(find.text('Clinic checkup'), findsOneWidget);
          await t.tap(find.text('Add record').first);
          await t.pumpAndSettle();
          _expectForm(t, width);
          expect(find.byType(AlertDialog), findsNothing);
          final action = _formAction('Add record');
          expect(t.widget<FilledButton>(action).onPressed, isNull);
          expect(posted, isEmpty);
          final title = _formField('Title');
          await _enter(t, title, ' ');
          expect(find.text('Give the record a title'), findsOneWidget);
          expect(t.widget<FilledButton>(action).onPressed, isNull);
          expect(posted, isEmpty);
          await _enter(t, title, 'Vaccination');
          expect(find.text('Give the record a title'), findsNothing);
          final kind =
              find.byWidgetPredicate((w) => w is EduFlowSearchSelect<String>);
          await _pick(t, kind, 'Counselling');
          expect(
              t
                  .widget<EduFlowSpringSwitchTile>(
                      find.byType(EduFlowSpringSwitchTile))
                  .value,
              isTrue);
          await _submit(t, 'Add record');
          expect(posted.single['title'], 'Vaccination');
          expect(posted.single['kind'], 'counselling');
          expect(posted.single['is_confidential'], true);
          expect(find.byType(EduFlowFormSheet), findsNothing);
          expect(t.takeException(), isNull);
        },
            () => MockClient((request) async {
                  final path = request.url.path;
                  if (request.method == 'POST') {
                    posted
                        .add(jsonDecode(request.body) as Map<String, dynamic>);
                    return _json({'id': 5});
                  }
                  if (path.endsWith('/students')) return _json([_student]);
                  if (path.endsWith('/health/students/17'))
                    return _json([
                      {
                        'id': 1,
                        'title': 'Clinic checkup',
                        'kind': 'clinic_visit',
                        'confidential': true,
                        'recorded_on': '2026-01-01'
                      }
                    ]);
                  return _json([]);
                }));
      });
    }
    testWidgets(
        'inventory edit keeps fields and writes through shared sheet at $width',
        (t) async {
      final writes = <Map<String, dynamic>>[];
      await http.runWithClient(() async {
        await _mount(t, width, Brightness.dark, const InventoryScreen());
        await t.tap(find.byTooltip('Item actions'));
        await t.pumpAndSettle();
        await t.tap(find.text('Edit'));
        await t.pumpAndSettle();
        _expectForm(t, width);
        expect(find.text('Chalk box'), findsWidgets);
        final item = _formField('Item');
        await _enter(t, item, 'New chalk box');
        await _submit(t, 'Save');
        expect(writes.single['name'], 'New chalk box');
        expect(writes.single['quantity'], 6.0);
        expect(t.takeException(), isNull);
      },
          () => MockClient((req) async {
                if (req.method == 'PUT') {
                  writes.add(jsonDecode(req.body) as Map<String, dynamic>);
                  return _json({});
                }
                if (req.url.path.endsWith('/inventory/items'))
                  return _json([
                    {
                      'id': 1,
                      'name': 'Chalk box',
                      'quantity': 6,
                      'available': 6,
                      'unit': 'box',
                      'status': 'in_store'
                    }
                  ]);
                return _json([]);
              }));
    });
    testWidgets('grade scale form fits bands and add action at $width',
        (t) async {
      await _mount(
          t,
          width,
          Brightness.light,
          Scaffold(
              body: Builder(
                  builder: (context) => TextButton(
                      onPressed: () => showGradeScaleForm(context),
                      child: const Text('Open')))));
      await t.tap(find.text('Open'));
      await t.pumpAndSettle();
      _expectForm(t, width);
      await t.ensureVisible(find.text('Add band'));
      await t.tap(find.text('Add band'));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    });
    testWidgets(
        'award creation uses shared student and category selectors at $width',
        (t) async {
      final writes = <Map<String, dynamic>>[];
      await http.runWithClient(() async {
        await _mount(t, width, Brightness.light, const AchievementsScreen());
        await t.tap(find.text('Add award'));
        await t.pumpAndSettle();
        _expectForm(t, width);
        expect(
            t.widget<FilledButton>(_formAction('Add award')).onPressed, isNull);
        await _pick(
            t,
            find.byWidgetPredicate(
                (w) => w is EduFlowSearchSelect<Map<String, dynamic>>),
            'Service student · Class 10');
        expect(
            t.widget<FilledButton>(_formAction('Add award')).onPressed, isNull);
        expect(writes, isEmpty);
        await _enter(t, _formField('What they won'), 'Class prize');
        await _pick(
            t,
            find.byWidgetPredicate((w) =>
                w is EduFlowSearchSelect<String> &&
                w.decoration.labelText == 'Category'),
            'Sports');
        await _submit(t, 'Add award');
        expect(writes.single['student_id'], 17);
        expect(writes.single['title'], 'Class prize');
        expect(writes.single['category'], 'sports');
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async {
                if (r.method == 'POST') {
                  writes.add(jsonDecode(r.body) as Map<String, dynamic>);
                  return _json({});
                }
                return _json(
                    r.url.path.endsWith('/students') ? [_student] : []);
              }));
    });
    testWidgets(
        'correct marks review uses sheet and keeps submitted value at $width',
        (t) async {
      final writes = <Map<String, dynamic>>[];
      await http.runWithClient(() async {
        await _mount(t, width, Brightness.dark, const RevaluationsScreen());
        await t.tap(find.byTooltip('Request actions'));
        await t.pumpAndSettle();
        await t.tap(find.text('Correct the mark'));
        await t.pumpAndSettle();
        _expectForm(t, width);
        final marks = _formField('Corrected marks');
        await _enter(t, marks, '101');
        expect(
            t.widget<FilledButton>(_formAction('Correct the mark')).onPressed,
            isNull);
        expect(writes, isEmpty);
        await _enter(t, marks, '85');
        await _submit(t, 'Correct the mark');
        expect(writes.single['new_marks'], 85.0);
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async {
                if (r.method == 'POST') {
                  writes.add(jsonDecode(r.body) as Map<String, dynamic>);
                  return _json({});
                }
                return _json([
                  {
                    'id': 1,
                    'student_name': 'Service student',
                    'subject_name': 'Math',
                    'old_marks': 75,
                    'max_marks': 100,
                    'reason': 'Requested review'
                  }
                ]);
              }));
    });
    testWidgets('attendance correction review note is kept at $width',
        (t) async {
      final writes = <Map<String, dynamic>>[];
      await http.runWithClient(() async {
        await _mount(
            t, width, Brightness.light, const AttendanceCorrectionsScreen());
        await t.tap(find.byTooltip('Request actions'));
        await t.pumpAndSettle();
        await t.tap(find.text('Approve the change'));
        await t.pumpAndSettle();
        _expectForm(t, width);
        await _enter(
            t,
            find.descendant(
                of: _form,
                matching: find.widgetWithText(TextField, 'Note (optional)')),
            'Verified');
        await _submit(t, 'Approve');
        expect(writes.single['note'], 'Verified');
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async {
                if (r.method == 'POST') {
                  writes.add(jsonDecode(r.body) as Map<String, dynamic>);
                  return _json({});
                }
                return _json([
                  {
                    'id': 1,
                    'student_name': 'Service student',
                    'old_status': 'absent',
                    'new_status': 'present'
                  }
                ]);
              }));
    });
    testWidgets('rider assignment returns actual student/route/stop at $width',
        (t) async {
      Map<String, dynamic>? result;
      await _mount(
          t,
          width,
          Brightness.dark,
          Scaffold(
              body: Builder(
                  builder: (c) => TextButton(
                      onPressed: () async {
                        result = await showRiderForm(c,
                            students: [_student],
                            routes: [
                              {'id': 11, 'name': 'North route'}
                            ],
                            loadStops: (_) async => [
                                  {'id': 22, 'name': 'Central stop'}
                                ]);
                      },
                      child: const Text('Open')))));
      await t.tap(find.text('Open'));
      await t.pumpAndSettle();
      _expectForm(t, width);
      await _pick(
          t,
          find.byWidgetPredicate(
              (w) => w is EduFlowSearchSelect<Map<String, dynamic>>),
          'Service student · Class 10');
      await _pick(
          t,
          find.byWidgetPredicate((w) => w is EduFlowSearchSelect<int>),
          'North route');
      await _pick(
          t,
          find.byWidgetPredicate((w) =>
              w is EduFlowSearchSelect<int?> &&
              w.decoration.labelText == 'Stop (optional)'),
          'Central stop');
      await _submit(t, 'Assign');
      expect(result, {
        'student_id': 17,
        'route_id': 11,
        'stop_id': 22,
        'direction': 'both'
      });
      expect(t.takeException(), isNull);
    });
    testWidgets('hostel bed allocation returns selected student at $width',
        (t) async {
      Map<String, dynamic>? result;
      await _mount(
          t,
          width,
          Brightness.light,
          Scaffold(
              body: Builder(
                  builder: (c) => TextButton(
                      onPressed: () async {
                        result = await showBedAllocationForm(c,
                            students: [_student], bedLabel: 'Bed A');
                      },
                      child: const Text('Open')))));
      await t.tap(find.text('Open'));
      await t.pumpAndSettle();
      _expectForm(t, width);
      await _pick(
          t,
          find.byWidgetPredicate(
              (w) => w is EduFlowSearchSelect<Map<String, dynamic>>),
          'Service student · Class 10');
      await _submit(t, 'Allocate');
      expect(result, {'student_id': 17});
      expect(t.takeException(), isNull);
    });
    testWidgets('transport live trip sheet renders without overflow at $width',
        (t) async {
      await http.runWithClient(() async {
        await _mount(t, width, Brightness.dark,
            const Scaffold(body: TransportLiveBoard()));
        await t.tap(find.text('BUS-1'));
        await t.pumpAndSettle();
        _expectForm(t, width);
        expect(find.text('Service student'), findsOneWidget);
        await t.tap(find.text('Drop'));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async {
                if (r.url.path.endsWith('/transport/live'))
                  return _json({
                    'vehicles': [
                      {
                        'route_id': 1,
                        'route_name': 'North',
                        'registration': 'BUS-1',
                        'position': {
                          'latitude': 17.1234,
                          'longitude': 83.1234,
                          'age_seconds': 5
                        }
                      }
                    ]
                  });
                return _json({
                  'riders': [
                    {
                      'student_name': 'Service student',
                      'stop': 'Central',
                      'status': 'boarded'
                    }
                  ],
                  'date': '2026-12-23',
                  'counts': {'boarded': 1}
                });
              }));
    });
  }
}
