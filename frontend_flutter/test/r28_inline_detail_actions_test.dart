import 'package:eduflow_app/widgets/read_only_record_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 1280.0]) {
    testWidgets('subject header actions align without stretching at $width',
        (t) async {
      t.view.physicalSize = Size(width, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      RecordPageAction? action;
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Builder(
                  builder: (ctx) => TextButton(
                      onPressed: () async {
                        action = await showReadOnlyRecord(ctx,
                            title: 'Geography',
                            heading: 'Subject details',
                            icon: Icons.book_outlined,
                            fields: {'Class': 'Grade 1 A', 'Credits': 3},
                            canEdit: true,
                            canDelete: true);
                      },
                      child: const Text('Open'))))));
      await t.tap(find.text('Open'));
      await t.pumpAndSettle();
      final heading = t.getRect(find.text('Subject details'));
      final edit = t.getRect(find.text('Edit'));
      final delete = t.getRect(find.text('Delete'));
      if (width > 800) {
        expect(edit.center.dy, closeTo(heading.center.dy, 2));
        expect(delete.left, greaterThan(edit.right));
        expect(heading.left, greaterThan(200));
      } else {
        expect(edit.top, greaterThan(heading.bottom));
      }
      await t.tap(find.text('Edit'));
      await t.pumpAndSettle();
      expect(action, RecordPageAction.edit);
      expect(t.takeException(), isNull);
    });
  }
}
