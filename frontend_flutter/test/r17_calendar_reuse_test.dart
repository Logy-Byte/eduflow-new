import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/screens/holidays_events_screen.dart';
import 'package:eduflow_app/widgets/eduflow_date_picker.dart';

class _Auth extends AuthProvider {
  @override
  bool hasPermission(String p) => true;
}

void main() {
  for (final mode in ['holidays', 'events']) {
    testWidgets(
        '$mode direct month and year refresh records without extra day tap',
        (t) async {
      t.view.physicalSize = const Size(320, 760);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final requested = <String>[];
      await http.runWithClient(() async {
        await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
            create: (_) => _Auth(),
            child: MaterialApp(home: HolidaysEventsScreen(mode: mode))));
        await t.pumpAndSettle();
        await t.tap(find.byType(EduFlowMonthPickerButton));
        await t.pumpAndSettle();
        await t.tap(find.widgetWithText(DropdownButtonFormField<int>, 'Year'));
        await t.pumpAndSettle();
        await t.tap(find.text('2025').last);
        await t.pumpAndSettle();
        await t.tap(find.widgetWithText(DropdownButtonFormField<int>, 'Month'));
        await t.pumpAndSettle();
        await t.tap(find.text('February').last);
        await t.pumpAndSettle();
        await t.tap(find.text('Choose date'));
        await t.pumpAndSettle();
        expect(requested.last, '2025-02');
        expect(find.text('February 2025'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async {
                requested.add(r.url.queryParameters['month'] ?? '');
                return http.Response(jsonEncode([]), 200,
                    headers: {'content-type': 'application/json'});
              }));
    });
  }
  testWidgets('shared picker month jump clamps day to valid new month',
      (t) async {
    DateTime? result;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
                builder: (ctx) => TextButton(
                    child: const Text('Open'),
                    onPressed: () async => result = await showEduFlowDatePicker(
                        context: ctx,
                        initialDate: DateTime(2026, 1, 31),
                        firstDate: DateTime(2025),
                        lastDate: DateTime(2027, 12, 31)))))));
    await t.tap(find.text('Open'));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(DropdownButtonFormField<int>, 'Month'));
    await t.pumpAndSettle();
    await t.tap(find.text('February').last);
    await t.pumpAndSettle();
    await t.tap(find.text('Choose date'));
    await t.pumpAndSettle();
    expect(result, DateTime(2026, 2, 28));
    expect(t.takeException(), isNull);
  });
}
