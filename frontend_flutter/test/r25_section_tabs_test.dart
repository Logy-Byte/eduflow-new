import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/widgets/eduflow_ui_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 390.0, 1024.0]) {
    for (final dark in [false, true]) {
      testWidgets(
          'secondary section tabs adapt and preserve selection $width dark=$dark',
          (t) async {
        t.view.physicalSize = Size(width, 650);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        var items = [
          'Stock',
          'Stock movements',
          'Issued items',
          'Suppliers',
          'Reports'
        ];
        var selected = items.first;
        late StateSetter update;
        var scale = 1.0;
        var reduced = false;
        await t.pumpWidget(MaterialApp(
          theme: dark ? AppConstants.darkTheme : AppConstants.lightTheme,
          home: StatefulBuilder(builder: (context, set) {
            update = set;
            return MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    textScaler: TextScaler.linear(scale),
                    disableAnimations: reduced),
                child: Scaffold(
                    body: Column(children: [
                  EduFlowFilterTabs<String>(
                    items: items,
                    selectedItem: selected,
                    labelBuilder: (value) => value,
                    onSelected: (value) => set(() => selected = value),
                  ),
                  Text('Showing: $selected'),
                ])));
          }),
        ));
        await t.pumpAndSettle();
        final tabs = find.byType(TabBar);
        expect(t.widget<TabBar>(tabs).indicator, isA<UnderlineTabIndicator>());
        expect(find.descendant(of: tabs, matching: find.byType(OutlinedButton)),
            findsNothing);
        for (final value in items) {
          final target = find.descendant(of: tabs, matching: find.text(value));
          await t.ensureVisible(target);
          await t.pumpAndSettle();
          await t.tap(target);
          await t.pumpAndSettle();
          expect(selected, value);
          expect(
              t.widget<TabBar>(tabs).controller!.index, items.indexOf(value));
          expect(find.text('Showing: $value'), findsOneWidget);
          expect(t.takeException(), isNull);
        }
        update(() {
          scale = 1.5;
          reduced = true;
          selected = 'Stock movements';
        });
        await t.pumpAndSettle();
        expect(t.widget<TabBar>(tabs).controller!.animationDuration,
            Duration.zero);
        expect(t.widget<TabBar>(tabs).controller!.index, 1);
        expect(t.takeException(), isNull);
        update(() {
          items = ['Stock', 'Issued items'];
          selected = 'Issued items';
        });
        await t.pumpAndSettle();
        expect(t.widget<TabBar>(tabs).controller!.length, 2);
        expect(t.widget<TabBar>(tabs).controller!.index, 1);
        expect(t.takeException(), isNull);
      });
    }
  }
}
