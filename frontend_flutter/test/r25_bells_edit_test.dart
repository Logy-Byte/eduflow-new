import 'dart:convert';

import 'package:eduflow_app/screens/bells_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/eduflow_form_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

class _Auth extends AuthProvider {
  _Auth(this.manage, this.delete);
  final bool manage, delete;
  @override
  bool hasPermission(String p) =>
      (p == 'settings.manage' && delete) || (p == 'students.manage' && manage);
}

http.Response _json(Object v) => http.Response(jsonEncode(v), 200,
    headers: {'content-type': 'application/json'});

class _Fixture {
  final schedules = List.generate(
      24,
      (i) => <String, dynamic>{
            'id': i + 1,
            'name': 'Schedule ${i + 1}',
            'shift_id': 5,
            'is_default': i == 0,
            'periods': [
              {'seq': 4, 'label': 'Assembly', 'start': '08:00', 'end': '08:30'}
            ],
          });
  final rotations = [
    <String, dynamic>{
      'id': 1,
      'name': 'Rotation one',
      'weeks': ['A', 'B'],
      'starts_on': '2026-12-01',
      'is_default': true
    },
  ];
  final mutations = <String>[];
  Future<http.Response> request(http.Request r) async {
    final path = r.url.path;
    if (path.endsWith('/bells/for-date')) {
      return _json({
        'schedule': schedules.first,
        'rotation': {'week': 'A'}
      });
    }
    final rows = path.contains('/schedules') ? schedules : rotations;
    if (r.method == 'GET') return _json(rows);
    mutations.add(r.method);
    final body = r.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(r.body) as Map<String, dynamic>;
    if (r.method == 'POST') {
      rows.add({...body, 'id': 100});
      return _json(rows.last);
    }
    final row = rows.firstWhere((x) => '${x['id']}' == path.split('/').last);
    if (r.method == 'DELETE') {
      rows.remove(row);
      return _json({'deleted': true});
    }
    expect(r.method, 'PUT');
    row.addAll(body);
    return _json(row);
  }
}

Future<void> _mount(WidgetTester t,
    {bool manage = true, bool delete = true}) async {
  t.view.physicalSize = const Size(320, 820);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
      create: (_) => _Auth(manage, delete),
      child: const MaterialApp(home: BellsScreen())));
  await t.pumpAndSettle();
}

Finder _field(int index) => find
    .descendant(
        of: find.byType(EduFlowFormSheet), matching: find.byType(TextFormField))
    .at(index);

void main() {
  testWidgets(
      'manager edits existing schedule, validates required name, preserves shift and period sequence, cancels delete, creates rotation',
      (t) async {
    final f = _Fixture();
    await http.runWithClient(() async {
      await _mount(t);
      expect(find.text('Today: Schedule 1 · A week · 1 slot'), findsOneWidget);
      await t.tap(find.text('Schedule 1'));
      await t.pumpAndSettle();
      expect(find.text('Bell schedule'), findsOneWidget);
      expect(find.text('Edit schedule'), findsOneWidget);
      expect(find.text('Delete schedule'), findsOneWidget);
      await t.tap(find.text('Edit schedule'));
      await t.pumpAndSettle();
      expect(find.text('Edit bell schedule'), findsOneWidget);
      expect(find.text('Assembly'), findsOneWidget);
      await t.enterText(_field(0), '');
      await t.pumpAndSettle();
      await t.tap(find.text('Save changes'));
      await t.pumpAndSettle();
      expect(find.text('Name it'), findsOneWidget);
      expect(f.mutations, isEmpty);
      await t.enterText(_field(0), 'Updated schedule');
      await t.pumpAndSettle();
      await t.tap(find.text('Save changes'));
      await t.pumpAndSettle();
      expect(f.mutations, ['PUT']);
      expect(f.schedules.first['shift_id'], 5);
      expect((f.schedules.first['periods'] as List).first['seq'], 4);
      expect(find.text('Updated schedule'), findsOneWidget);
      await t.tap(find.text('Updated schedule'));
      await t.pumpAndSettle();
      await t.tap(find.text('Delete schedule'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(f.mutations, ['PUT']);
      expect(find.text('Bell schedule'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      await t.tap(find.text('Rotations'));
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Rotation actions'));
      await t.pumpAndSettle();
      await t.tap(find.text('Edit rotation'));
      await t.pumpAndSettle();
      expect(find.text('A, B'), findsOneWidget);
      await t.enterText(_field(1), 'A, A');
      await t.pumpAndSettle();
      await t.tap(find.text('Save changes'));
      await t.pumpAndSettle();
      expect(find.text('Each week needs a different label'), findsOneWidget);
      await t.enterText(_field(1), 'A, B, C');
      await t.pumpAndSettle();
      await t.tap(find.text('Save changes'));
      await t.pumpAndSettle();
      expect(f.mutations, ['PUT', 'PUT']);
      expect(f.rotations.first['weeks'], ['A', 'B', 'C']);
      await t.tap(find.byTooltip('Rotation actions'));
      await t.pumpAndSettle();
      await t.tap(find.text('Edit rotation'));
      await t.pumpAndSettle();
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(f.mutations, ['PUT', 'PUT']);
      await t.tap(find.text('Add rotation'));
      await t.pumpAndSettle();
      await t.enterText(_field(0), 'New rotation');
      await t.tap(find.widgetWithText(FilledButton, 'Add rotation'));
      await t.pumpAndSettle();
      expect(f.mutations, ['PUT', 'PUT', 'POST']);
      expect(find.text('New rotation'), findsOneWidget);
      expect(t.takeException(), isNull);
    }, () => MockClient(f.request));
  });
  for (final edit in [false, true]) {
    testWidgets('permission split: edit=$edit, no settings delete', (t) async {
      final f = _Fixture();
      await http.runWithClient(() async {
        await _mount(t, manage: edit, delete: false);
        await t.tap(find.byTooltip('Schedule actions').first);
        await t.pumpAndSettle();
        expect(
            find.text('Edit schedule'), edit ? findsOneWidget : findsNothing);
        expect(find.text('Delete schedule'), findsNothing);
        await t.tap(find.text('View details'));
        await t.pumpAndSettle();
        expect(
            find.text('Edit schedule'), edit ? findsOneWidget : findsNothing);
        expect(find.text('Delete schedule'), findsNothing);
        expect(f.mutations, isEmpty);
        expect(t.takeException(), isNull);
      }, () => MockClient(f.request));
    });
  }
}
