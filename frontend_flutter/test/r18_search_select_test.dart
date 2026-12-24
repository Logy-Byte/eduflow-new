import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/core/responsive_layout.dart';

void main() {
  const search = ValueKey('eduflow-select-search');
  const results = ValueKey('eduflow-select-results');
  for (final width in [320.0, 390.0, 1200.0]) {
    for (final dark in [false, true]) {
      testWidgets(
          'search 2000 typed options, preserve selected id at $width dark=$dark',
          (t) async {
        t.view.physicalSize = Size(width, 840);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        int? selected = 1;
        int callbacks = 0;
        final entries = <DropdownMenuItem<int>>[
          for (int i = 1; i <= 2000; i++)
            DropdownMenuItem(value: i, child: Text('Student $i')),
          const DropdownMenuItem(
              enabled: false, value: 3000, child: Text('Disabled Person')),
          const DropdownMenuItem(
            value: 9999,
            child: Row(children: [
              Icon(Icons.person),
              Expanded(child: Text('Asha Kumar')),
            ]),
          ),
        ];
        await t.pumpWidget(MaterialApp(
          theme: dark ? ThemeData.dark() : ThemeData.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(1.3)),
            child: child!,
          ),
          home: Scaffold(
            body: StatefulBuilder(builder: (context, setState) {
              return Padding(
                padding: const EdgeInsets.all(16),
                child: EduFlowSearchSelect<int>(
                  decoration: const InputDecoration(labelText: 'Person'),
                  value: selected,
                  items: entries,
                  onChanged: (v) {
                    callbacks++;
                    setState(() => selected = v);
                  },
                ),
              );
            }),
          ),
        ));
        final field = find.byType(EduFlowSearchSelect<int>);
        await t.tap(field);
        await t.pumpAndSettle();
        final finder = find.byKey(search);
        expect(finder, findsOneWidget);
        final mobile = !EduFlowResponsive.usesCenteredModal(width);
        final editable =
            find.descendant(of: finder, matching: find.byType(EditableText));
        bool hasSearchFocus() =>
            t.widget<EditableText>(editable).focusNode.hasFocus;
        // Mobile opens with its choices unobscured; desktop long lists
        // remain keyboard-first. Both must accept focus on an explicit tap.
        expect(hasSearchFocus(), !mobile);
        if (mobile) {
          expect(t.testTextInput.isVisible, isFalse);
          await t.tap(finder);
          await t.pumpAndSettle();
        }
        expect(hasSearchFocus(), isTrue);
        expect(t.testTextInput.isVisible, isTrue);
        final list = find.byKey(results);
        expect(list, findsOneWidget);
        // List virtualization: only visible children, not all 2,002 records.
        expect(
            find
                .descendant(of: list, matching: find.byType(InkWell))
                .evaluate()
                .length,
            lessThan(50));
        await t.enterText(finder, 'sTuDent 1999');
        await t.pump();
        expect(find.text('Student 1999'), findsOneWidget);
        expect(find.text('Student 1998'), findsNothing);
        await t.testTextInput.receiveAction(TextInputAction.search);
        await t.pumpAndSettle();
        expect(selected, 1999);
        expect(callbacks, 1);
        expect(find.text('Student 1999'), findsOneWidget);
        await t.tap(field);
        await t.pumpAndSettle();
        expect(hasSearchFocus(), !mobile);
        if (mobile) {
          expect(t.testTextInput.isVisible, isFalse);
          await t.tap(finder);
          await t.pumpAndSettle();
          expect(hasSearchFocus(), isTrue);
        }
        await t.enterText(finder, 'disabled person');
        await t.pump();
        await t.tap(find.text('Disabled Person'));
        await t.pump();
        expect(callbacks, 1);
        expect(finder, findsOneWidget);
        await t.enterText(finder, 'no matching data');
        await t.pump();
        expect(find.text('No matching options'), findsOneWidget);
        await t.tap(find.byTooltip('Clear search'));
        await t.pump();
        expect(list, findsOneWidget);
        await t.enterText(finder, 'kumar asha');
        await t.pump();
        expect(find.text('Asha Kumar'), findsOneWidget);
        await t.tap(find.text('Asha Kumar'));
        await t.pumpAndSettle();
        expect(selected, 9999);
        expect(callbacks, 2);
        await t.tap(field);
        await t.pumpAndSettle();
        await t.enterText(finder, 'Student 5');
        await t.pump();
        await t.tap(find.byTooltip('Cancel selection'));
        await t.pumpAndSettle();
        expect(callbacks, 2);
        expect(selected, 9999);
        expect(t.takeException(), isNull);
      });
    }
  }

  testWidgets(
      'optional null choice differs from cancel, validation and disabled intact',
      (t) async {
    int? selected = 7;
    var changes = 0;
    final key = GlobalKey<FormState>();
    await t.pumpWidget(MaterialApp(home: Scaffold(
      body: StatefulBuilder(builder: (c, setState) {
        return Form(
            key: key,
            child: Column(children: [
              EduFlowSearchSelect<int?>(
                value: selected,
                decoration: const InputDecoration(labelText: 'Teacher'),
                items: const [
                  DropdownMenuItem(value: null, child: Text('No teacher')),
                  DropdownMenuItem(value: 7, child: Text('Teacher Seven')),
                ],
                onChanged: (v) {
                  changes++;
                  setState(() => selected = v);
                },
                validator: (v) => v == null ? 'Choose teacher' : null,
              ),
              EduFlowSearchSelect<int>(
                decoration: const InputDecoration(labelText: 'Empty disabled'),
                items: const [],
                onChanged: (_) => fail('Empty disabled selector changed'),
              ),
            ]));
      }),
    )));
    await t
        .tap(find.widgetWithText(EduFlowSearchSelect<int>, 'Empty disabled'));
    await t.pumpAndSettle();
    expect(find.byKey(search), findsNothing);
    await t.tap(find.byType(EduFlowSearchSelect<int?>));
    await t.pumpAndSettle();
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pumpAndSettle();
    expect(selected, 7);
    expect(changes, 0);
    await t.tap(find.byType(EduFlowSearchSelect<int?>));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(search), 'no teacher');
    await t.pump();
    await t.tap(find.text('No teacher'));
    await t.pumpAndSettle();
    expect(selected, isNull);
    expect(changes, 1);
    expect(key.currentState!.validate(), isFalse);
    await t.pump();
    expect(find.text('Choose teacher'), findsOneWidget);
  });

  testWidgets(
      'mobile inset leaves search visible and external dependent choice clears',
      (t) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    int? selected = 7;
    await t.pumpWidget(MaterialApp(home: Scaffold(
      body: StatefulBuilder(builder: (c, setState) {
        return Column(children: [
          EduFlowSearchSelect<int>(
            value: selected,
            decoration: const InputDecoration(labelText: 'Student'),
            items: const [
              DropdownMenuItem(value: 7, child: Text('Student Seven'))
            ],
            onChanged: (v) => setState(() => selected = v),
          ),
          TextButton(
              onPressed: () => setState(() => selected = null),
              child: const Text('Change class')),
        ]);
      }),
    )));
    expect(find.text('Student Seven'), findsOneWidget);
    await t.tap(find.text('Change class'));
    await t.pump();
    expect(find.text('Student Seven'), findsNothing);
    await t.tap(find.byType(EduFlowSearchSelect<int>));
    await t.pumpAndSettle();
    t.view.viewInsets = const FakeViewPadding(bottom: 300);
    await t.pumpAndSettle();
    expect(t.getBottomLeft(find.byKey(search)).dy, lessThan(340));
    expect(t.takeException(), isNull);
    await t.tap(find.byTooltip('Cancel selection'));
    await t.pumpAndSettle();
    expect(selected, isNull);
  });
}
