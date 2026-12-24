import 'package:eduflow_app/core/responsive_layout.dart';
import 'package:eduflow_app/widgets/eduflow_content_width.dart';
import 'package:eduflow_app/widgets/eduflow_module_scaffold.dart';
import 'package:eduflow_app/widgets/academic_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('body families fill actual pane and retain full-width header',
      (t) async {
    addTearDown(t.view.reset);
    for (final width in [320.0, 768.0, 1024.0, 1920.0, 2560.0]) {
      t.view.physicalSize = Size(width, 900);
      t.view.devicePixelRatio = 1;
      final rail = width >= 900 ? 248.0 : 0.0;
      for (final cap in [
        EduFlowResponsive.directoryMaxWidth,
        EduFlowResponsive.recordMaxWidth,
        EduFlowResponsive.focusedMaxWidth,
      ]) {
        await t.pumpWidget(MaterialApp(
          home: Row(children: [
            SizedBox(width: rail),
            Expanded(
              child: Scaffold(
                appBar: AppBar(title: const Text('Detail')),
                body: EduFlowContentWidth(
                  maxWidth: cap,
                  child: const SizedBox(
                    key: ValueKey('body'),
                    height: 200,
                  ),
                ),
              ),
            ),
          ]),
        ));
        await t.pumpAndSettle();
        final pane = width - rail;
        final rect = t.getRect(find.byKey(const ValueKey('body')));
        expect(rect.width, closeTo(pane.clamp(0, cap), .1));
        expect(rect.center.dx, closeTo(rail + pane / 2, .1));
        expect(t.getSize(find.byType(AppBar)).width, closeTo(pane, .1));
        expect(t.takeException(), isNull);
      }
    }
  });

  testWidgets('module directory and academic details use shared measures',
      (t) async {
    addTearDown(t.view.reset);
    t.view.physicalSize = const Size(1920, 1080);
    t.view.devicePixelRatio = 1;
    await t.pumpWidget(const MaterialApp(
      home: EduFlowModuleScaffold(
        title: 'Directory',
        subtitle: '',
        icon: Icons.people,
        body: SizedBox.expand(key: ValueKey('directory')),
      ),
    ));
    await t.pumpAndSettle();
    expect(t.getSize(find.byKey(const ValueKey('directory'))).width,
        EduFlowResponsive.directoryMaxWidth);
    await t.pumpWidget(const MaterialApp(
      home: AcademicPage(title: 'Record', children: [
        AcademicFact('Subject', 'Mathematics'),
      ]),
    ));
    await t.pumpAndSettle();
    expect(t.getSize(find.byType(ListView)).width,
        EduFlowResponsive.recordMaxWidth);
    expect(t.getSize(find.byType(AppBar)).width, 1920);
    expect(t.takeException(), isNull);
  });
}
