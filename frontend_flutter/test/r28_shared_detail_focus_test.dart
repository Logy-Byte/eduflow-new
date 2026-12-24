import 'package:eduflow_app/widgets/read_only_record_page.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
      'detail edits remain visible on cancel and close only on committed change',
      (t) async {
    var attempts = 0;
    await t.pumpWidget(
        MaterialApp(home: Scaffold(body: Builder(builder: (context) {
      return TextButton(
          onPressed: () => showReadOnlyRecord(context,
                  heading: 'Record details',
                  title: 'School record',
                  icon: Icons.archive_outlined,
                  fields: {
                    'Related exam': {'name': 'Term exam', 'id': 42},
                    'Status': 'in_progress'
                  },
                  canEdit: true, onEdit: () async {
                attempts++;
                return attempts == 2;
              }),
          child: const Text('Open'));
    }))));
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    expect(find.text('Term exam'), findsOneWidget);
    expect(find.textContaining('id:'), findsNothing);
    expect(find.text('In progress'), findsOneWidget);
    expect(find.byKey(const ValueKey('eduflow-vector-ArchiveBox')),
        findsOneWidget);
    await t.tap(find.text('Edit'));
    await t.pumpAndSettle();
    expect(find.text('School record'), findsOneWidget);
    await t.tap(find.text('Edit'));
    await t.pumpAndSettle();
    expect(find.text('School record'), findsNothing);
    expect(attempts, 2);
  });

  testWidgets(
      'short mobile chooser does not open or restore keyboard automatically',
      (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    int? chosen;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Column(children: [
      const TextField(key: ValueKey('root-search')),
      EduFlowSearchSelect<int>(items: const [
        DropdownMenuItem(value: 1, child: Text('Sample room')),
        DropdownMenuItem(value: 2, child: Text('Other room'))
      ], onChanged: (v) => chosen = v),
    ]))));
    await t.tap(find.byKey(const ValueKey('root-search')));
    await t.showKeyboard(find.byKey(const ValueKey('root-search')));
    await t.tap(find.byType(EduFlowSearchSelect<int>));
    await t.pumpAndSettle();
    final search = find.byKey(const ValueKey('eduflow-select-search'));
    final editor = t.widget<EditableText>(
        find.descendant(of: search, matching: find.byType(EditableText)));
    expect(editor.focusNode.hasFocus, false);
    await t.tap(find.text('Sample room'));
    await t.pumpAndSettle();
    expect(chosen, 1);
    final root = t.widget<EditableText>(find.descendant(
        of: find.byKey(const ValueKey('root-search')),
        matching: find.byType(EditableText)));
    expect(root.focusNode.hasFocus, false);
    expect(search, findsNothing);
  });
}
