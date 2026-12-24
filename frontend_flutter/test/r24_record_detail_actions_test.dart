import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/widgets/read_only_record_page.dart';
import 'package:eduflow_app/widgets/module_directory_row.dart';

void main() {
  for (final width in [320.0, 390.0]) {
    for (final dark in [false, true]) {
      testWidgets(
          'detail actions are visible and use identical guarded callbacks $width $dark',
          (t) async {
        t.view.physicalSize = Size(width, 840);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        var edits = 0, deletes = 0, resumes = 0, forbidden = 0;
        await t.pumpWidget(MaterialApp(
          theme: dark ? AppConstants.darkTheme : AppConstants.lightTheme,
          home: Scaffold(body: Builder(builder: (context) {
            final actions = [
              ModuleDirectoryAction(
                  Icons.play_arrow, 'Resume', () => resumes++),
              ModuleDirectoryAction(Icons.pause, 'Paused', () => forbidden++,
                  enabled: false),
            ];
            Future<void> open() async {
              final result = await showReadOnlyRecord(context,
                  heading: 'Campaign details',
                  title: 'School notice',
                  icon: Icons.campaign,
                  fields: {
                    'Status': 'Paused',
                    'Message preview': 'Fictional details'
                  },
                  canEdit: true,
                  canDelete: true,
                  actions: actions);
              if (result == RecordPageAction.edit) edits++;
              if (result == RecordPageAction.delete) deletes++;
            }

            return Column(children: [
              ModuleDirectoryRow(
                  title: 'School notice',
                  icon: Icons.campaign,
                  onOpen: open,
                  menuTooltip: 'Campaign actions',
                  actions: actions),
              TextButton(
                  onPressed: () => showReadOnlyRecord(context,
                      heading: 'Delivery details',
                      title: 'Delivery record',
                      icon: Icons.email,
                      fields: {'Status': 'Delivered'}),
                  child: const Text('Immutable log')),
            ]);
          })),
        ));
        await t.pumpAndSettle();
        for (final entry in ['Edit', 'Delete', 'Resume']) {
          await t.tap(find.text('School notice'));
          await t.pumpAndSettle();
          expect(find.text('Fictional details'), findsOneWidget);
          expect(find.byType(TextField), findsNothing,
              reason: 'detail is read-only');
          expect(find.text('Edit'), findsOneWidget);
          expect(find.text('Delete'), findsOneWidget);
          expect(find.widgetWithText(FilledButton, 'Resume'), findsOneWidget);
          expect(
              t
                  .widget<FilledButton>(
                      find.widgetWithText(FilledButton, 'Paused'))
                  .onPressed,
              isNull);
          await t.tap(find.widgetWithText(FilledButton, entry));
          await t.pumpAndSettle();
          expect(find.text('Campaign details'), findsNothing);
        }
        expect([edits, deletes, resumes, forbidden], [1, 1, 1, 0]);
        await t.tap(find.text('Immutable log'));
        await t.pumpAndSettle();
        expect(find.text('Delivery record'), findsOneWidget);
        expect(find.text('Edit'), findsNothing);
        expect(find.text('Delete'), findsNothing);
        expect(t.takeException(), isNull);
      });
    }
  }
}
