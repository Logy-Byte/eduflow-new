import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:eduflow_app/widgets/eduflow_icon_map.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:eduflow_app/widgets/eduflow_ui_components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('all drawer and contextual dock icons use the shared vector family', () {
    for (final destination in AppShell.destinations) {
      expect(eduFlowGlyphs[destination.icon], isNotNull,
          reason: destination.title);
    }
  });

  testWidgets('new sidebar destinations render distinct shared vectors',
      (t) async {
    const icons = <IconData>[
      Icons.folder_shared_outlined,
      Icons.family_restroom_rounded,
      Icons.how_to_reg_rounded,
      Icons.backup_outlined,
    ];
    final names = icons.map((icon) => eduFlowGlyphs[icon]!).toList();
    expect(names.toSet(), hasLength(icons.length));
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Row(
          children: [for (final icon in icons) EduFlowIcon(icon)],
        ),
      ),
    ));
    for (final name in names) {
      expect(find.byKey(ValueKey('eduflow-vector-$name')), findsOneWidget);
    }
    expect(t.takeException(), isNull);
  });

  for (final width in [320.0, 390.0, 1200.0]) {
    for (final dark in [false, true]) {
      testWidgets('shared menu labels have icon spacing at $width dark=$dark',
          (t) async {
        t.view.physicalSize = Size(width, 800);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(MaterialApp(
          theme: dark ? ThemeData.dark() : ThemeData.light(),
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(c).copyWith(
              textScaler: TextScaler.linear(width == 320 ? 1.5 : 1),
            ),
            child: child!,
          ),
          home: const Scaffold(
            body: Center(
              child: SizedBox(
                  width: 150,
                  child: EduFlowActionLabel(
                    icon: Icons.delete_outline,
                    label: 'Delete record',
                  )),
            ),
          ),
        ));
        final icon = find.byType(EduFlowIcon);
        final text = find.text('Delete record');
        expect(t.getRect(text).left - t.getRect(icon).right,
            greaterThanOrEqualTo(10));
        expect(t.takeException(), isNull);
      });
    }
  }
}
