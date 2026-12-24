import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/widgets/eduflow_form_sheet.dart';
import 'package:eduflow_app/widgets/eduflow_date_picker.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:eduflow_app/widgets/eduflow_icon_map.dart';
import 'package:eduflow_app/widgets/eduflow_canvas_glyphs.dart';

void main() {
  testWidgets('keyboard keeps last bottom-sheet form field above inset at 320',
      (t) async {
    t.view.physicalSize = const Size(320, 800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
        theme: AppConstants.lightTheme,
        home: Scaffold(
            body: Builder(
                builder: (ctx) => TextButton(
                    onPressed: () => showEduFlowForm(
                        context: ctx,
                        builder: (_) => EduFlowFormSheet(
                                title: 'Edit',
                                body: Column(children: [
                                  for (var i = 0; i < 13; i++)
                                    Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 14),
                                        child: TextField(
                                            key: ValueKey('field-$i'),
                                            decoration: InputDecoration(
                                                labelText: 'Field $i')))
                                ]),
                                actions: [
                                  FilledButton(
                                      onPressed: () {},
                                      child: const Text('Save'))
                                ])),
                    child: const Text('Open'))))));
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    final field = find.byKey(const ValueKey('field-12'));
    await t.ensureVisible(field);
    await t.tap(field);
    await t.pumpAndSettle();
    t.view.viewInsets = const FakeViewPadding(bottom: 320);
    await t.pump();
    await t.pump(const Duration(milliseconds: 220));
    await t.pumpAndSettle();
    final rect = t.getRect(field);
    expect(rect.bottom, lessThanOrEqualTo(480));
    await t.enterText(field, 'visible draft');
    await t.pumpAndSettle();
    expect(find.text('visible draft'), findsOneWidget);
    expect(t.takeException(), isNull);
    t.view.resetViewInsets();
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(milliseconds: 200));
  });
  testWidgets(
      'custom date chooser direct year/month and valid date, no manual entry',
      (t) async {
    t.view.physicalSize = const Size(320, 760);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    DateTime? result;
    await t.pumpWidget(MaterialApp(
        theme: AppConstants.darkTheme,
        home: Scaffold(
            body: Builder(
                builder: (ctx) => TextButton(
                    child: const Text('Date'),
                    onPressed: () async => result = await showEduFlowDatePicker(
                        context: ctx,
                        initialDate: DateTime(2026, 12, 5),
                        firstDate: DateTime(2025, 1, 1),
                        lastDate: DateTime(2027, 12, 31)))))));
    await t.tap(find.text('Date'));
    await t.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    await t.tap(find.byKey(const ValueKey('eduflow-year-select')));
    await t.pumpAndSettle();
    await t.tap(find.text('2025').last);
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(DropdownButtonFormField<int>, 'Month'));
    await t.pumpAndSettle();
    await t.tap(find.text('February').last);
    await t.pumpAndSettle();
    await t.tap(find.text('14'));
    await t.pumpAndSettle();
    await t.tap(find.text('Choose date'));
    await t.pumpAndSettle();
    expect(result, DateTime(2025, 2, 14));
    expect(t.takeException(), isNull);
  });
  testWidgets('genuine compiled vectors and distinct contact glyphs',
      (t) async {
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Row(children: const [
      EduFlowIcon(Icons.tag_rounded),
      EduFlowContactGlyph(parent: false, email: false),
      EduFlowContactGlyph(parent: true, email: true)
    ]))));
    await t.pumpAndSettle();
    expect(eduFlowGlyphs[Icons.tag_rounded], 'Tag01');
    expect(
        find.byWidgetPredicate(
            (w) => w is CustomPaint && w.painter is EduFlowCanvasGlyphPainter),
        findsNWidgets(3));
    expect(t.takeException(), isNull);
  });
}
