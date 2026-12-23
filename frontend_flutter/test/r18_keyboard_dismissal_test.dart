import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/widgets/eduflow_keyboard_aware.dart';
import 'package:eduflow_app/widgets/eduflow_form_sheet.dart';

void main() {
  for (final resize in [false, true]) {
    testWidgets('dismissed IME does not reopen, resize=$resize', (t) async {
      t.view.physicalSize = const Size(320, 760);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final node = FocusNode();
      addTearDown(node.dispose);
      final field = const Key('input');
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Builder(
                  builder: (c) => TextButton(
                      onPressed: () => showEduFlowModal<void>(
                          context: c,
                          builder: (_) => EduFlowFormSheet(
                              title: 'Form',
                              body: Column(children: [
                                const SizedBox(height: 240),
                                TextField(key: field, focusNode: node)
                              ]))),
                      child: const Text('Open'))))));
      await t.tap(find.text('Open'));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(field));
      await t.tap(find.byKey(field));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(field), 'Retain this draft');
      expect(node.hasFocus, isTrue);
      if (resize) {
        t.view.physicalSize = const Size(320, 440);
      } else {
        t.view.viewInsets = const FakeViewPadding(bottom: 320);
      }
      await t.pumpAndSettle();
      expect(node.hasFocus, isTrue);
      if (resize) {
        t.view.physicalSize = const Size(320, 760);
      } else {
        t.view.viewInsets = const FakeViewPadding();
      }
      await t.pumpAndSettle();
      await t.pump(const Duration(milliseconds: 500));
      expect(node.hasFocus, isFalse);
      expect(find.text('Retain this draft'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.ensureVisible(find.byKey(field));
      await t.tap(find.byKey(field));
      await t.pumpAndSettle();
      expect(node.hasFocus, isTrue,
          reason: 'a deliberate subsequent tap reopens input');
      await t.pumpWidget(const SizedBox.shrink());
    });
  }
}
