import 'package:eduflow_app/widgets/crud_dialogs.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 1920.0]) {
    testWidgets(
        'confirmation bounded, icon-labelled and non-mutating on cancel at $width',
        (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(width, 800);
      addTearDown(t.view.reset);
      bool? result;
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Builder(
        builder: (context) => TextButton(
            onPressed: () async {
              result = await confirmDelete(context,
                  title: 'Delete class?', message: 'Delete sample class?');
            },
            child: const Text('Ask')),
      ))));
      await t.tap(find.text('Ask'));
      await t.pumpAndSettle();
      final dialog = t.widget<AlertDialog>(find.byType(AlertDialog));
      final shape = dialog.shape as RoundedRectangleBorder;
      expect(shape.borderRadius, BorderRadius.circular(10));
      expect(dialog.constraints?.maxWidth, 420);
      expect(
          find.byWidgetPredicate(
              (w) => w is EduFlowIcon && w.icon == Icons.close_rounded),
          findsOneWidget);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(result, false);
      await t.tap(find.text('Ask'));
      await t.pumpAndSettle();
      await t.tap(find.text('Delete'));
      await t.pumpAndSettle();
      expect(result, true);
      expect(t.takeException(), isNull);
    });
  }
}
