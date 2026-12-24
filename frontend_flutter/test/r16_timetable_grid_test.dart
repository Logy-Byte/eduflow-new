import 'package:eduflow_app/widgets/eduflow_spring_switch.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/screens/timetable_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';

class _Auth extends AuthProvider {
  _Auth(this.manage);
  final bool manage;
  @override
  bool hasPermission(String permission) =>
      permission != 'timetable.manage' || manage;
}

final fixtures = <Map<String, dynamic>>[
  {
    'id': 1,
    'day_of_week': 0,
    'period_number': 1,
    'subject_name': 'Mathematics',
    'teacher_name': 'Ms Rao',
    'slot_type': 'regular',
    'start_time': '09:00',
    'end_time': '09:45'
  },
  {
    'id': 2,
    'day_of_week': 0,
    'period_number': 2,
    'slot_type': 'leisure',
    'start_time': '09:45',
    'end_time': '10:00'
  },
  {
    'id': 3,
    'day_of_week': 6,
    'period_number': 1,
    'subject_name': 'Science',
    'slot_type': 'regular',
    'start_time': '10:00',
    'end_time': '10:45'
  },
  {
    'id': 4,
    'day_of_week': 0,
    'period_number': 1,
    'subject_name': 'Physics',
    'slot_type': 'regular',
    'start_time': '10:00',
    'end_time': '10:45'
  },
];

void main() {
  for (final width in [320.0, 390.0, 1200.0]) {
    testWidgets('week grid preserves all slots and actual Sunday at $width',
        (t) async {
      t.view.physicalSize = Size(width, 820);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await http.runWithClient(() async {
        await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
          create: (_) => _Auth(false),
          child: MaterialApp(
              theme: width == 320 ? ThemeData.dark() : ThemeData.light(),
              home: const TimetableScreen()),
        ));
        await t.pumpAndSettle();
        expect(find.byKey(const ValueKey('weekly-timetable-grid')),
            findsOneWidget);
        expect(find.text('Sun'), findsOneWidget);
        expect(find.text('Physics'), findsOneWidget);
        expect(find.text('Mathematics'), findsOneWidget);
        expect(find.text('Break / leisure'), findsOneWidget);
        expect(find.byTooltip('Add period 3 on Monday'), findsNothing);
        final mathematics = find.text('Mathematics');
        await t.ensureVisible(mathematics);
        await t.tap(mathematics);
        await t.pumpAndSettle();
        expect(find.text('Session details'), findsOneWidget);
        expect(find.byTooltip('Delete session'), findsNothing);
        expect(find.byType(AlertDialog), findsNothing);
        await t.pageBack();
        await t.pumpAndSettle();
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async {
                Object body = [];
                if (r.url.path.endsWith('/classes'))
                  body = [
                    {'id': 1, 'name': 'Class 1', 'section': 'A'}
                  ];
                if (r.url.path.endsWith('/timetable')) body = fixtures;
                return http.Response(jsonEncode(body), 200,
                    headers: {'content-type': 'application/json'});
              }));
    });
  }
  testWidgets('add cell uses exact period and keeps existing break type',
      (t) async {
    t.view.physicalSize = const Size(390, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final writes = <Map<String, dynamic>>[];
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
          create: (_) => _Auth(true),
          child: const MaterialApp(home: TimetableScreen())));
      await t.pumpAndSettle();
      final add = find.byKey(const ValueKey('timetable-add-0-3'));
      await t.ensureVisible(add);
      await t.tap(add);
      await t.pumpAndSettle();
      final period =
          find.widgetWithText(TextFormField, 'Period number (1 to 8) *');
      expect(t.widget<TextFormField>(period).controller?.text, '3');
      final leisure = find.byType(EduFlowSpringSwitchTile);
      await t.ensureVisible(leisure);
      await t.tap(leisure);
      await t.pumpAndSettle();
      final submit = find.widgetWithText(FilledButton, 'Add Leisure');
      await t.ensureVisible(submit);
      await t.tap(submit);
      await t.pumpAndSettle();
      expect(writes.single['period_number'], 3);
      expect(writes.single['day_of_week'], 0);
      expect(writes.single['slot_type'], 'leisure');
      expect(writes.single['class_id'], 1);
      await t.pump(const Duration(seconds: 4)); // let success toast expire
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    },
        () => MockClient((r) async {
              Object data = [];
              if (r.url.path.endsWith('/classes'))
                data = [
                  {'id': 1, 'name': 'Class 1', 'section': 'A'}
                ];
              if (r.url.path.endsWith('/timetable')) {
                data = fixtures;
                if (r.method == 'POST') {
                  writes.add(Map<String, dynamic>.from(jsonDecode(r.body)));
                  data = {'ok': true};
                }
              }
              return http.Response(jsonEncode(data), 200,
                  headers: {'content-type': 'application/json'});
            }));
  });
}
