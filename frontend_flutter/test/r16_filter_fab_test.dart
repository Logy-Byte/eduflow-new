import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/widgets/eduflow_ui_components.dart';
import 'package:eduflow_app/widgets/eduflow_scroll_fab.dart';

void main() {
  testWidgets('rounded menu preserves existing filter selection on 320',
      (t) async {
    t.view.physicalSize = const Size(320, 700);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    var selected = 'All wings';
    await t.pumpWidget(MaterialApp(
        theme: AppConstants.lightTheme,
        home: Scaffold(
            body: StatefulBuilder(
                builder: (_, set) => EduFlowFilterMenu<String>(
                    items: const ['All wings', 'Primary', 'Secondary'],
                    selectedItem: selected,
                    labelBuilder: (s) => s,
                    onSelected: (s) => set(() => selected = s),
                    prefix: 'Wing')))));
    await t.tap(find.text('Wing: All wings'));
    await t.pumpAndSettle();
    await t.tap(find.text('Primary'));
    await t.pumpAndSettle();
    expect(selected, 'Primary');
    expect(find.text('Wing: Primary'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
  testWidgets('scroll FAB stays collapsed after idle and expands only at top',
      (t) async {
    t.view.physicalSize = const Size(320, 700);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
        theme: AppConstants.lightTheme,
        home: EduFlowScrollFabScope(
            child: Scaffold(
                floatingActionButton: EduFlowAdaptiveFab(
                    onPressed: () {},
                    icon: const Icon(Icons.add),
                    label: const Text('Add student')),
                body: ListView.builder(
                    itemCount: 50,
                    itemBuilder: (_, i) =>
                        ListTile(title: Text('Student $i')))))));
    final fab = find.byType(FloatingActionButton);
    expect(t.widget<FloatingActionButton>(fab).isExtended, true);
    final gesture = await t.startGesture(const Offset(150, 500));
    await gesture.moveBy(const Offset(0, -160));
    await t.pump(const Duration(milliseconds: 250));
    expect(t.widget<FloatingActionButton>(fab).isExtended, false);
    await gesture.up();
    await t.pumpAndSettle();
    await t.pump(const Duration(milliseconds: 250));
    await t.pumpAndSettle();
    expect(t.widget<FloatingActionButton>(fab).isExtended, false);
    final scroll = t.state<ScrollableState>(find.byType(Scrollable));
    scroll.position.jumpTo(scroll.position.minScrollExtent);
    await t.pumpAndSettle();
    expect(t.widget<FloatingActionButton>(fab).isExtended, true);
    expect(t.takeException(), isNull);
  });
}
