import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/widgets/plans_view.dart';

void main() {
  testWidgets('plans dialog lists plans, marks the current one, has no buy action', (t) async {
    await t.pumpWidget(MaterialApp(
      home: Builder(builder: (c) => Scaffold(body: ElevatedButton(
        onPressed: () => showPlansDialog(c, currentPlanName: 'EduFlow Academy', plans: [
          {'name': 'EduFlow Starter', 'monthly_price': 4999.0, 'currency': 'INR', 'description': 'Small', 'features': ['Up to 300 Students']},
          {'name': 'EduFlow Academy', 'monthly_price': 12999.0, 'currency': 'INR', 'features': ['3 Campuses']},
        ]),
        child: const Text('open')))),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.text('EduFlow Starter'), findsOneWidget);
    expect(find.text('INR 4999 / month'), findsOneWidget);
    expect(find.text('Current plan'), findsOneWidget);
    expect(find.text('• 3 Campuses'), findsOneWidget);
    expect(find.textContaining('Upgrade'), findsNothing);
    expect(find.textContaining('Buy'), findsNothing);
    await t.tap(find.text('Close'));
    await t.pumpAndSettle();
    expect(find.text('Subscription plans'), findsNothing);
  });

  testWidgets('empty list says so', (t) async {
    await t.pumpWidget(MaterialApp(
      home: Builder(builder: (c) => Scaffold(body: ElevatedButton(
        onPressed: () => showPlansDialog(c, plans: const []), child: const Text('open')))),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.text('No plans are listed.'), findsOneWidget);
  });

  testWidgets('short stored plan name still marks the matching plan', (t) async {
    await t.pumpWidget(MaterialApp(
      home: Builder(builder: (c) => Scaffold(body: ElevatedButton(
        onPressed: () => showPlansDialog(c, currentPlanName: 'Academy', plans: [
          {'name': 'EduFlow Starter', 'slug': 'starter', 'features': []},
          {'name': 'EduFlow Academy', 'slug': 'academy', 'features': []},
        ]),
        child: const Text('open')))),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.text('Current plan'), findsOneWidget);
  });
}
