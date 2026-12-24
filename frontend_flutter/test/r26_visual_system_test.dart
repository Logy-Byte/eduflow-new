import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/widgets/eduflow_thin_scrollbar.dart';
import 'package:eduflow_app/widgets/eduflow_loading_indicator.dart';
import 'package:eduflow_app/widgets/eduflow_value_bar.dart';
import 'package:eduflow_app/widgets/eduflow_record_title.dart';

void main() {
  for (final width in [320.0, 390.0, 1200.0]) {
    for (final rtl in [false, true]) {
      testWidgets('scrollbar has a dedicated end gutter $width rtl=$rtl',
          (t) async {
        t.view.physicalSize = Size(width, 700);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await t.pumpWidget(MaterialApp(
            home: Directionality(
          textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
          child: Scaffold(
              body: EduFlowThinScrollbar(
                  builder: (_, c) => ListView.builder(
                      controller: c,
                      itemCount: 30,
                      itemBuilder: (_, i) => SizedBox(
                          key: ValueKey('card-$i'),
                          height: 66,
                          child: Card(
                              margin: EdgeInsets.zero,
                              child: Text('Record $i')))))),
        )));
        await t.pumpAndSettle();
        final rail = t.getRect(find.byType(RawScrollbar));
        final card = t.getRect(find.byKey(const ValueKey('card-0')));
        expect(rtl ? card.left - rail.left : rail.right - card.right,
            greaterThanOrEqualTo(eduFlowScrollbarGutter));
        await t.drag(find.byType(ListView), const Offset(0, -320));
        await t.pumpAndSettle();
        expect(
            t
                .widget<RawScrollbar>(find.byType(RawScrollbar))
                .controller!
                .offset,
            greaterThan(0));
        expect(t.takeException(), isNull);
      });
    }
  }
  testWidgets('geometric loader animates only when allowed and disposes',
      (t) async {
    await t.pumpWidget(const MaterialApp(
        home: Scaffold(body: Center(child: EduFlowLoadingIndicator()))));
    await t.pump(const Duration(milliseconds: 200));
    expect(t.binding.hasScheduledFrame, isTrue);
    await t.pumpWidget(const MaterialApp(
        home: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Scaffold(body: Center(child: EduFlowLoadingIndicator())))));
    await t.pumpAndSettle();
    expect(t.binding.hasScheduledFrame, isFalse);
    await t.pumpWidget(const SizedBox.shrink());
    expect(t.takeException(), isNull);
  });
  test(
      'metric only displays valid real data and consistent readable transition',
      () {
    expect(EduFlowValueBar.fraction('83', 100), .83);
    expect(EduFlowValueBar.fraction(null, 100), isNull);
    expect(EduFlowValueBar.fraction(4, 0), isNull);
    expect(EduFlowValueBar.fraction(101, 100), isNull);
    expect(eduFlowIdentityForward.inMilliseconds, 480);
    expect(eduFlowIdentityReverse.inMilliseconds, 380);
  });
}
