import 'package:eduflow_app/widgets/eduflow_form_sheet.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:eduflow_app/widgets/eduflow_thin_scrollbar.dart';
import 'package:eduflow_app/widgets/student_form_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final size in [
    const Size(320, 640),
    const Size(768, 430),
    const Size(1440, 900)
  ]) {
    for (final dark in [false, true]) {
      testWidgets(
          'form adapts to ${size.width}x${size.height} at 1.5x dark=$dark',
          (t) async {
        t.view.physicalSize = size;
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        final form = GlobalKey<FormState>();
        int? picked;
        await t.pumpWidget(MaterialApp(
          theme: dark
              ? ThemeData.dark(useMaterial3: true)
              : ThemeData.light(useMaterial3: true),
          builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c).copyWith(
                  textScaler: const TextScaler.linear(1.5),
                  disableAnimations: true),
              child: child!),
          home: Scaffold(
              body: Builder(
            builder: (ctx) => TextButton(
                onPressed: () => showEduFlowForm<void>(
                    context: ctx,
                    builder: (context) => EduFlowFormSheet(
                          title: 'Registration details',
                          subtitle:
                              'Review the required information and choose the appropriate student',
                          icon: Icons.person,
                          body: Form(
                              key: form,
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    TextFormField(
                                        key: const ValueKey('name'),
                                        decoration: const InputDecoration(
                                            label: StudentFormLabel(
                                                'Student name',
                                                required: true)),
                                        autovalidateMode:
                                            AutovalidateMode.onUserInteraction,
                                        validator: (v) => (v ?? '').isEmpty
                                            ? 'Enter a name'
                                            : null),
                                    const SizedBox(height: 16),
                                    EduFlowSearchSelect<int>(
                                        items: const [
                                          DropdownMenuItem(
                                              value: 1,
                                              child: Text('Verified student')),
                                          DropdownMenuItem(
                                              value: 2,
                                              child: Text('Another student')),
                                        ],
                                        onChanged: (v) => picked = v,
                                        decoration: const InputDecoration(
                                            label: StudentFormLabel('Student',
                                                required: true))),
                                    const SizedBox(height: 16),
                                    const TextField(
                                        decoration: InputDecoration(
                                            labelText: 'Optional comment')),
                                  ])),
                          actions: [
                            TextButton(
                                onPressed: () => Navigator.pop(context),
                                child: const Text('Cancel')),
                            FilledButton(
                                onPressed: () => form.currentState!.validate(),
                                child: const Text('Save changes'))
                          ],
                        )),
                child: const Text('Open form')),
          )),
        ));
        await t.tap(find.text('Open form'));
        await t.pumpAndSettle();
        final surface = find.byKey(const ValueKey('eduflow-form-surface'));
        final surfaceRect = t.getRect(surface);
        expect(surfaceRect.width, lessThanOrEqualTo(size.width));
        final bodyScroll = find
            .descendant(
                of: surface, matching: find.byType(SingleChildScrollView))
            .first;
        expect(t.getSize(bodyScroll).height, greaterThan(100),
            reason: 'pinned header and footer must leave an accessible body');
        final name = find.byKey(const ValueKey('name'));
        await t.ensureVisible(name);
        final nameRect = t.getRect(name);
        final gutter = find
            .descendant(
                of: surface,
                matching: find
                    .byKey(const ValueKey('eduflow-scrollbar-content-gutter')))
            .first;
        final gutterRect = t.getRect(gutter);
        final scrollRect = t.getRect(bodyScroll);
        // The actual scroll area excludes the scrollbar rail. The field spans
        // that available width minus the 20dp input paddings on both sides.
        expect(gutterRect.right - scrollRect.right,
            closeTo(eduFlowScrollbarGutter, 0.1));
        expect(nameRect.left, closeTo(scrollRect.left + 20, 0.1));
        expect(nameRect.right, closeTo(scrollRect.right - 20, 0.1));
        final border = size.width < 640 ? 0.0 : 1.2;
        expect(
            nameRect.width,
            closeTo(
                surfaceRect.width - 40 - eduFlowScrollbarGutter - 2 * border,
                0.2));
        await t.enterText(name, 'A');
        await t.enterText(name, '');
        await t.pumpAndSettle();
        expect(find.text('Enter a name'), findsOneWidget);
        await t.enterText(name, 'Student A');
        await t.pumpAndSettle();
        expect(find.text('Enter a name'), findsNothing);
        t.view.viewInsets =
            FakeViewPadding(bottom: size.height < 500 ? 185 : 260);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull,
            reason: 'visible layout with keyboard');
        expect(name.hitTestable(), findsOneWidget);
        t.view.resetViewInsets();
        await t.pumpAndSettle();
        expect(t.getSize(bodyScroll).height, greaterThan(100),
            reason: 'restored viewport can show at least one complete input');
        final choose = find.byType(EduFlowSearchSelect<int>);
        await t.ensureVisible(choose);
        await t.pumpAndSettle();
        if (choose.hitTestable().evaluate().isEmpty) {
          final scroller = find
              .descendant(
                  of: surface, matching: find.byType(SingleChildScrollView))
              .first;
          await t.drag(scroller, const Offset(0, -110));
          await t.pumpAndSettle();
        }
        expect(choose.hitTestable(), findsOneWidget,
            reason: 'selector after keyboard closes');
        await t.tap(choose);
        await t.pumpAndSettle();
        final search = find.byKey(const ValueKey('eduflow-select-search'));
        expect(search, findsOneWidget);
        await t.enterText(search, 'verified');
        await t.pumpAndSettle();
        await t.tap(find.text('Verified student'));
        await t.pumpAndSettle();
        expect(picked, 1);
        await t.ensureVisible(find.text('Save changes'));
        expect(find.text('Save changes').hitTestable(), findsOneWidget);
        expect(t.takeException(), isNull);
      });
    }
  }
}
