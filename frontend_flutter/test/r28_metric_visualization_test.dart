import 'package:eduflow_app/widgets/eduflow_value_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final dark in [false, true]) {
    testWidgets(
        'real score renders compact radial dots with exact percentage dark=$dark',
        (t) async {
      await t.binding.setSurfaceSize(const Size(320, 720));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(MaterialApp(
        theme: dark ? ThemeData.dark() : ThemeData.light(),
        home: const Scaffold(
            body: Column(children: [
          EduFlowValueBar(value: 85, total: 100, label: 'History score'),
          EduFlowDotMeter(fraction: .87, label: 'Commerce score'),
          EduFlowValueBar(value: null, total: 100, label: 'Missing score'),
        ])),
      ));
      await t.pumpAndSettle();
      expect(find.text('85%'), findsOneWidget);
      expect(find.text('0%'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.byKey(const ValueKey('eduflow-dot-meter')), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
