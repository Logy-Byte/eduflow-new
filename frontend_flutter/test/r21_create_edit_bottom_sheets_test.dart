import 'dart:convert';

import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/screens/classes_screen.dart';
import 'package:eduflow_app/screens/students_screen.dart';
import 'package:eduflow_app/screens/teachers_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/eduflow_form_sheet.dart';
import 'package:eduflow_app/widgets/student_form_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

class _Manager extends AuthProvider {
  @override
  bool hasPermission(String _) => true;
}

http.Response _json(Object response) => http.Response(jsonEncode(response), 200,
    headers: {'content-type': 'application/json'});

final _sheet = find.byType(EduFlowFormSheet);
Finder _inside(Finder child) => find.descendant(of: _sheet, matching: child);
Finder _field(String label) => _inside(find.descendant(
      of: find
          .byWidgetPredicate((w) => w is StudentFormField && w.label == label),
      matching: find.byType(TextFormField),
    ));

Future<void> _mount(WidgetTester t, double width, Widget screen) async {
  t.view.physicalSize = Size(width, 840);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
    create: (_) => _Manager(),
    child: MaterialApp(
      theme: width == 390 ? AppConstants.darkTheme : AppConstants.lightTheme,
      builder: (c, child) => MediaQuery(
        data: MediaQuery.of(c).copyWith(
          textScaler: const TextScaler.linear(1.2),
          disableAnimations: true,
        ),
        child: child!,
      ),
      home: screen,
    ),
  ));
  await t.pumpAndSettle();
}

void _expectForm(WidgetTester t, double width, String title,
    {bool retainedMobileSheet = false}) {
  final opensAsDesktop =
      width >= eduFlowDesktopDialogBreakpoint && !retainedMobileSheet;
  final centered = find.byKey(const ValueKey('eduflow-centered-modal'));
  expect(
      find.byType(BottomSheet), opensAsDesktop ? findsNothing : findsOneWidget);
  expect(centered, opensAsDesktop ? findsOneWidget : findsNothing);
  expect(_inside(find.text(title)), findsOneWidget);
  final rect = t.getRect(find.byKey(const ValueKey('eduflow-form-surface')));
  expect(rect.center.dx, closeTo(width / 2, 1));
  if (opensAsDesktop) {
    expect(rect.center.dy, closeTo(420, 1));
    expect(rect.bottom, lessThan(840));
  } else {
    expect(rect.bottom, closeTo(840, 1));
  }
  expect(rect.top, greaterThan(0));
  expect(rect.left, greaterThanOrEqualTo(0));
  expect(rect.right, lessThanOrEqualTo(width));
  if (width >= eduFlowDesktopDialogBreakpoint) {
    expect(rect.width, lessThanOrEqualTo(eduFlowDesktopDialogMaxWidth));
  }
  expect(t.takeException(), isNull);
}

Future<void> _type(WidgetTester t, Finder field, String value) async {
  await t.ensureVisible(field);
  await t.enterText(field, value);
  await t.pumpAndSettle();
}

void main() {
  for (final width in [320.0, 390.0, 1200.0]) {
    testWidgets(
        'Faculty creation and edit adapt to mobile sheet or desktop dialog at $width',
        (t) async {
      final requests = <http.Request>[];
      var teacher = <String, dynamic>{
        'id': 15,
        'user_id': 25,
        'full_name': 'Demo Teacher',
        'employee_code': 'FAC-15',
        'is_active': true,
      };
      await http.runWithClient(() async {
        await _mount(t, width, const TeachersScreen());
        await t.tap(find.text('Add faculty'));
        await t.pumpAndSettle();
        _expectForm(t, width, 'Add faculty');
        await _type(t, _field('Full name'), 'New Teacher');
        await _type(t, _field('Email'), 'new@example.invalid');
        await _type(t, _field('First password'), 'TestPass123');
        await _type(t, _field('Confirm first password'), 'TestPass123');
        await t.tap(_inside(find.widgetWithText(FilledButton, 'Add')));
        await t.pumpAndSettle();
        expect(_sheet, findsNothing);
        expect(requests.where((r) => r.method == 'POST').length, 1);
        expect(jsonDecode(requests.firstWhere((r) => r.method == 'POST').body),
            containsPair('full_name', 'New Teacher'));
        await t.tap(find.byTooltip('Faculty actions for New Teacher'));
        await t.pumpAndSettle();
        await t.tap(find.text('Edit faculty'));
        await t.pumpAndSettle();
        _expectForm(t, width, 'Edit faculty');
        await _type(t, _field('Full name'), 'Updated Teacher');
        await t.tap(_inside(find.widgetWithText(FilledButton, 'Save')));
        await t.pumpAndSettle();
        expect(_sheet, findsNothing);
        final save = requests.singleWhere((r) => r.method == 'PUT');
        expect(save.url.path, endsWith('/teachers/15'));
        expect(jsonDecode(save.body),
            containsPair('full_name', 'Updated Teacher'));
        expect(find.text('Updated Teacher'), findsOneWidget);
        await t.pump(const Duration(seconds: 4));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async {
                requests.add(r);
                if (r.method == 'POST' || r.method == 'PUT') {
                  teacher = {
                    ...teacher,
                    ...jsonDecode(r.body) as Map<String, dynamic>
                  };
                  return _json(teacher);
                }
                return _json(r.url.path.endsWith('/teachers') ? [teacher] : []);
              }));
    });

    testWidgets(
        'Classes create and edit adapt to mobile sheet or desktop dialog at $width',
        (t) async {
      final writes = <http.Request>[];
      var record = <String, dynamic>{
        'id': 1,
        'name': 'Grade 8',
        'section': 'A',
        'capacity': 30
      };
      await http.runWithClient(() async {
        await _mount(t, width, const ClassesScreen());
        await t.tap(find.text('Add class'));
        await t.pumpAndSettle();
        _expectForm(t, width, 'Add class');
        await _type(
            t,
            _inside(find.widgetWithText(TextFormField, 'Class name *')),
            'Grade 9');
        await _type(
            t, _inside(find.widgetWithText(TextFormField, 'Section *')), 'B');
        await _type(
            t, _inside(find.widgetWithText(TextFormField, 'Capacity *')), '35');
        await t.tap(_inside(find.widgetWithText(FilledButton, 'Add')));
        await t.pumpAndSettle();
        expect(_sheet, findsNothing);
        expect(writes.length, 1);
        expect(jsonDecode(writes.first.body),
            {'name': 'Grade 9', 'section': 'B', 'capacity': 35});
        await t.tap(find.byTooltip('Class actions'));
        await t.pumpAndSettle();
        expect(find.text('Delete class'), findsOneWidget);
        await t.tap(find.text('Edit class'));
        await t.pumpAndSettle();
        _expectForm(t, width, 'Edit class');
        await _type(
            t,
            _inside(find.widgetWithText(TextFormField, 'Class name *')),
            'Updated Class');
        await t.tap(_inside(find.widgetWithText(FilledButton, 'Save')));
        await t.pumpAndSettle();
        expect(_sheet, findsNothing);
        expect(writes.length, 2);
        expect(writes.last.method, 'PUT');
        expect(writes.last.url.path, endsWith('/classes/1'));
        expect(jsonDecode(writes.last.body),
            {'name': 'Updated Class', 'section': 'B', 'capacity': 35});
        await t.pump(const Duration(seconds: 4));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async {
                if (r.method == 'POST' || r.method == 'PUT') {
                  writes.add(r);
                  record = {
                    ...record,
                    ...jsonDecode(r.body) as Map<String, dynamic>
                  };
                  return _json(record);
                }
                return _json(r.url.path.endsWith('/classes') ? [record] : []);
              }));
    });

    testWidgets('Long student wizard keyboard and discard at $width',
        (t) async {
      var writes = 0;
      await http.runWithClient(() async {
        await _mount(t, width, const StudentsScreen());
        await t.tap(find.text('Add student'));
        await t.pumpAndSettle();
        _expectForm(t, width, 'Step 1: Add Student');
        final input = _field('Parent Email (for Parent Login)');
        await t.ensureVisible(input);
        await t.tap(input);
        await t.pumpAndSettle();
        t.view.viewInsets = const FakeViewPadding(bottom: 340);
        await t.pumpAndSettle();
        expect(t.getRect(input).bottom, lessThanOrEqualTo(500));
        final action =
            _inside(find.widgetWithText(FilledButton, 'Save Student & Next'));
        expect(t.getRect(action).bottom, lessThanOrEqualTo(500));
        await t.enterText(input, 'parent@example.invalid');
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        t.view.resetViewInsets();
        await t.pumpAndSettle();
        await t.tap(_inside(find.text('Cancel')));
        await t.pumpAndSettle();
        expect(find.text('Unsaved changes'), findsOneWidget);
        await t.tap(find.text('Keep editing'));
        await t.pumpAndSettle();
        expect(find.text('parent@example.invalid'), findsOneWidget);
        expect(_sheet, findsOneWidget);
        await t.tap(_inside(find.text('Cancel')));
        await t.pumpAndSettle();
        await t.tap(find.text('Discard changes'));
        await t.pumpAndSettle();
        expect(_sheet, findsNothing);
        expect(writes, 0);
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async {
                if (r.method != 'GET') writes++;
                return _json(r.url.path.endsWith('/classes')
                    ? [
                        {'id': 7, 'name': 'Class A', 'section': 'A'}
                      ]
                    : []);
              }));
    });
  }
  testWidgets(
      'Open guarded draft resizes live and cannot dismiss by scrim or drag',
      (t) async {
    t.view.physicalSize = const Size(320, 840);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
            builder: (context) => ElevatedButton(
                  onPressed: () => showEduFlowForm<void>(
                    context: context,
                    builder: (_) => const EduFlowFormSheet(
                      title: 'Draft record',
                      body: TextField(
                          decoration: InputDecoration(labelText: 'Draft')),
                    ),
                  ),
                  child: const Text('Open'),
                )),
      ),
    ));
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    _expectForm(t, 320, 'Draft record');
    final draft = _inside(find.widgetWithText(TextField, 'Draft'));
    await _type(t, draft, 'Preserved text');
    final oldWidth =
        t.getSize(find.byKey(const ValueKey('eduflow-form-surface'))).width;
    await t.tapAt(const Offset(160, 40));
    await t.pumpAndSettle();
    expect(_sheet, findsOneWidget);
    await t.drag(_inside(find.text('Draft record')), const Offset(0, 350));
    await t.pumpAndSettle();
    expect(_sheet, findsOneWidget);
    t.view.physicalSize = const Size(1200, 840);
    await t.pumpAndSettle();
    // Keep the initially-open protected mobile route through the resize; it
    // must retain the draft and its dismissal guard. Newly-opened wide
    // routes are centered (exercised above at 1200).
    _expectForm(t, 1200, 'Draft record', retainedMobileSheet: true);
    expect(t.getSize(find.byKey(const ValueKey('eduflow-form-surface'))).width,
        greaterThan(oldWidth));
    expect(find.text('Preserved text'), findsOneWidget);
    await t.tap(_inside(find.byTooltip('Close')));
    await t.pumpAndSettle();
    expect(_sheet, findsNothing);
  });
}
