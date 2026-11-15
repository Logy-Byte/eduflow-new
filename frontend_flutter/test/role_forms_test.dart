import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/widgets/role_forms.dart';

final groups = [
  {'module': 'students', 'label': 'Students', 'permissions': [
    {'key': 'students.view', 'label': 'View students'},
    {'key': 'students.manage', 'label': 'Manage students'},
  ]},
];

Future<void> open(WidgetTester t, void Function(Map<String, dynamic>?) done, {Map<String, dynamic>? role}) async {
  await t.pumpWidget(MaterialApp(
    home: Builder(builder: (c) => Scaffold(body: ElevatedButton(
      onPressed: () async => done(await showRoleDialog(c, groups: groups, role: role)),
      child: const Text('open')))),
  ));
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
}

void main() {
  test('roleKeyFromName', () {
    expect(roleKeyFromName(' Front Desk (Staff) '), 'front_desk_staff');
    expect(roleKeyFromName('!!!'), '');
  });

  testWidgets('create returns name, derived key and chosen permissions', (t) async {
    Map<String, dynamic>? out;
    await open(t, (v) => out = v);
    await t.enterText(find.byType(TextField).first, 'Front Desk');
    await t.tap(find.text('View students'));
    await t.pump();
    await t.tap(find.text('Create role'));
    await t.pumpAndSettle();
    expect(out, {'name': 'Front Desk', 'description': '', 'permissions': ['students.view'], 'key': 'front_desk'});
  });

  testWidgets('empty name is rejected and dialog stays open', (t) async {
    Map<String, dynamic>? out;
    await open(t, (v) => out = v);
    await t.tap(find.text('Create role'));
    await t.pump();
    expect(find.text('Enter a role name.'), findsOneWidget);
    expect(out, isNull);
  });

  testWidgets('edit prefills, shows key, sends no key', (t) async {
    Map<String, dynamic>? out;
    await open(t, (v) => out = v, role: {'id': 3, 'name': 'Clerk', 'key': 'clerk', 'description': 'd', 'permissions': ['students.manage']});
    expect(find.text('Key: clerk'), findsOneWidget);
    await t.tap(find.text('View students'));
    await t.pump();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(out!.containsKey('key'), false);
    expect(out!['permissions'], ['students.manage', 'students.view']);
  });
}
