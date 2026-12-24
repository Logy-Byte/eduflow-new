import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:eduflow_app/widgets/eduflow_module_scaffold.dart';
import 'package:eduflow_app/widgets/eduflow_scroll_fab.dart';
import 'package:eduflow_app/widgets/eduflow_toast.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 390.0, 1200.0]) {
    for (final dark in [false, true]) {
      testWidgets('module header and toast match directory $width dark=$dark',
          (t) async {
        await t.binding.setSurfaceSize(Size(width, 800));
        addTearDown(() => t.binding.setSurfaceSize(null));
        var reloads = 0;
        var adds = 0;
        await t.pumpWidget(MaterialApp(
          theme: AppConstants.themeFor(AppConstants.primaryIndigo,
              dark ? Brightness.dark : Brightness.light),
          home: Builder(
              builder: (context) => EduFlowModuleScaffold(
                  title: 'Campus operations',
                  subtitle: 'Incidents, parent-teacher meetings and surveys',
                  icon: Icons.apartment_rounded,
                  onReload: () => reloads++,
                  floatingActionButton: EduFlowAdaptiveFab(
                      onPressed: () => adds++,
                      icon: const EduFlowIcon(Icons.add),
                      label: const Text('Report an incident')),
                  body: Align(
                    alignment: Alignment.topLeft,
                    child: TextButton(
                        onPressed: () => EduFlowToast.show(
                            context, 'Example incident added'),
                        child: const Text('Notify')),
                  ))),
        ));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
        expect(find.byTooltip('Reload'), findsNothing);
        final gesture = await t.startGesture(const Offset(140, 220));
        await gesture.moveBy(const Offset(0, 145));
        await gesture.up();
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('Report an incident'));
        expect(reloads, 1);
        expect(adds, 1);
        await t.tap(find.text('Notify'));
        await t.pumpAndSettle();
        final notice = find.text('Example incident added');
        expect(notice, findsOneWidget);
        final rich = t.widget<RichText>(
            find.descendant(of: notice, matching: find.byType(RichText)).first);
        final style = rich.text.style!;
        expect(style.decoration, TextDecoration.none);
        expect(style.fontFamily, AppConstants.uiFontFamily);
        await t.tap(find.byTooltip('Dismiss notification'));
        await t.pumpAndSettle();
        expect(notice, findsNothing);
        expect(t.takeException(), isNull);
      });
    }
  }
}
