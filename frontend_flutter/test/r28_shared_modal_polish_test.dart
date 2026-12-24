import 'package:eduflow_app/widgets/eduflow_edit_guard.dart';
import 'package:eduflow_app/widgets/eduflow_form_sheet.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 1200.0]) {
    testWidgets('form action alignment and dirty guard safe choices at $width',
        (t) async {
      t.view.physicalSize = Size(width, 840);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final controller = TextEditingController(text: 'Draft student');
      addTearDown(controller.dispose);
      bool? result;
      var saved = 0;

      await t.pumpWidget(
          MaterialApp(home: Scaffold(body: Builder(builder: (context) {
        return TextButton(
            onPressed: () async {
              result = await showEduFlowForm<bool>(
                  context: context,
                  builder: (ctx) {
                    return EduFlowDirtyGuard(
                      dirty: true,
                      child: EduFlowFormSheet(
                        title: 'New student',
                        body: TextField(controller: controller),
                        // Reversed input order intentionally: the shared footer must
                        // place Cancel before the save/next action on every viewport.
                        actions: [
                          FilledButton.icon(
                            key: const ValueKey('save-student-next'),
                            onPressed: () {
                              saved++;
                              Navigator.pop(ctx, true);
                            },
                            icon:
                                const EduFlowIcon(Icons.arrow_forward_rounded),
                            label: const Text('Save Student & Next'),
                          ),
                          const SizedBox(width: 8),
                          TextButton(
                              key: const ValueKey('cancel-form'),
                              onPressed: () => Navigator.maybePop(ctx),
                              child: const Text('Cancel')),
                        ],
                      ),
                    );
                  });
            },
            child: const Text('Open form'));
      }))));
      await t.tap(find.text('Open form'));
      await t.pumpAndSettle();
      final form = find.byKey(const ValueKey('eduflow-form-surface'));
      final surface = t.widget<Container>(form);
      expect((surface.decoration! as BoxDecoration).borderRadius,
          width < 640 ? BorderRadius.zero : BorderRadius.circular(10));
      final save = find.byKey(const ValueKey('save-student-next'));
      final cancel = find.byKey(const ValueKey('cancel-form'));
      final saveRect = t.getRect(save);
      final cancelRect = t.getRect(cancel);
      expect(saveRect.right, greaterThanOrEqualTo(cancelRect.right));
      expect(
          saveRect.top == cancelRect.top
              ? saveRect.left > cancelRect.left
              : saveRect.top > cancelRect.top,
          isTrue);
      expect(t.getRect(form).right - saveRect.right, inInclusiveRange(19, 22));
      expect(find.descendant(of: cancel, matching: find.byType(EduFlowIcon)),
          findsOneWidget);

      await t.tap(cancel);
      await t.pumpAndSettle();
      expect(find.text('Unsaved changes'), findsOneWidget);
      final close = find.byKey(const ValueKey('eduflow-guard-close'));
      expect(t.widget<IconButton>(close).style?.shape?.resolve({}),
          isA<CircleBorder>());
      final discard = find.widgetWithText(TextButton, 'Discard changes');
      final keep = find.widgetWithText(FilledButton, 'Keep editing');
      expect(find.descendant(of: discard, matching: find.byType(EduFlowIcon)),
          findsOneWidget);
      expect(find.descendant(of: keep, matching: find.byType(EduFlowIcon)),
          findsOneWidget);
      if (width >= 640) {
        expect(t.widget<AlertDialog>(find.byType(AlertDialog)).shape,
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)));
      }
      await t.tap(close);
      await t.pumpAndSettle();
      expect(find.text('Unsaved changes'), findsNothing);
      expect(controller.text, 'Draft student');
      expect(result, isNull);
      expect(saved, 0);

      await t.tap(cancel);
      await t.pumpAndSettle();
      await t.tap(keep);
      await t.pumpAndSettle();
      expect(find.text('Unsaved changes'), findsNothing);
      expect(find.byType(EduFlowFormSheet), findsOneWidget);

      // The Save Student & Next callback is still the original action.
      await t.tap(save);
      await t.pumpAndSettle();
      expect(saved, 1);
      expect(result, isTrue);
      expect(find.byType(EduFlowFormSheet), findsNothing);
      expect(t.takeException(), isNull);

      await t.tap(find.text('Open form'));
      await t.pumpAndSettle();
      await t.tap(cancel);
      await t.pumpAndSettle();
      await t.tap(discard);
      await t.pumpAndSettle();
      expect(result, isNull);
      expect(saved, 1);
      expect(find.byType(EduFlowFormSheet), findsNothing);
    });
  }
}
