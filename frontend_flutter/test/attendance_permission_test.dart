import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/screens/attendance_screen.dart';
import 'package:eduflow_app/screens/student_detail_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/attendance_month_calendar.dart';
import 'package:eduflow_app/widgets/eduflow_paginator.dart';

class _Auth extends AuthProvider {
  final bool canMark;
  _Auth(this.canMark);
  @override
  bool hasPermission(String perm) =>
      perm == 'attendance.mark' && canMark || perm == 'leaves.apply';
}

http.Response _json(Object? value) => http.Response(jsonEncode(value), 200,
    headers: {'content-type': 'application/json'});
void main() {
  for (final entry in [
    (320.0, false, 1.0),
    (390.0, true, 1.0),
    (1440.0, true, 1.0),
    (320.0, true, 1.8)
  ]) {
    testWidgets(
        'class attendance full route ${entry.$1} mark=${entry.$2} text=${entry.$3}',
        (t) async {
      await t.binding.setSurfaceSize(Size(entry.$1, 800));
      addTearDown(() => t.binding.setSurfaceSize(null));
      final requests = <http.Request>[];
      final students = [
        for (var i = 1; i <= 23; i++)
          {'id': i, 'full_name': 'Student $i', 'roll_number': '$i'}
      ];
      await http.runWithClient(() async {
        await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
            create: (_) => _Auth(entry.$2),
            child: MaterialApp(
                theme: ThemeData.dark(),
                builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context).copyWith(
                        textScaler: TextScaler.linear(entry.$3),
                        disableAnimations: true),
                    child: child!),
                home: const AttendanceScreen())));
        await t.pumpAndSettle();
        expect(find.text('Attendance Rate'), findsNothing);
        expect(find.text('Grade 10 - A'), findsOneWidget);
        if (entry.$1 == 1440) {
          expect(t.getRect(find.text('Grade 10 - A')).top,
              t.getRect(find.text('Grade 10 - B')).top);
        }
        await t.tap(find.text('Grade 10 - A'));
        await t.pumpAndSettle();
        expect(find.text('Student roll sheet'), findsOneWidget);
        expect(find.text('Save Sheet'), findsNothing);
        expect(find.text('Edit attendance'),
            entry.$2 ? findsOneWidget : findsNothing);
        expect(find.text('Attendance Rate'), findsOneWidget);
        final first = find.text('Student 1');
        await t.scrollUntilVisible(first, 120,
            scrollable: find.byType(Scrollable).first);
        await t.ensureVisible(first);
        await t.pumpAndSettle();
        expect(first, findsOneWidget);
        if (entry.$1 == 1440) {
          expect(t.getRect(first).top, t.getRect(find.text('Student 2')).top);
          expect(t.getRect(first).left,
              lessThan(t.getRect(find.text('Student 2')).left));
        }
        if (entry.$2) {
          expect(find.widgetWithText(ChoiceChip, 'Absent'), findsNothing);
          await t.tap(find.text('Edit attendance'));
          await t.pumpAndSettle();
          expect(find.text('Save Sheet'), findsOneWidget);
          if (entry.$1 == 1440) {
            expect(t.getRect(find.text('Student 1')).top,
                lessThan(t.getRect(find.text('Student 2')).top));
          }
          final absent = find.widgetWithText(ChoiceChip, 'Absent').first;
          await t.scrollUntilVisible(absent, 100,
              scrollable: find.byType(Scrollable).first);
          await t.ensureVisible(absent);
          await t.pumpAndSettle();
          await t.tap(absent);
          await t.pumpAndSettle();
          await t.tap(find.byTooltip('Back'));
          await t.pumpAndSettle();
          expect(find.text('Unsaved changes'), findsOneWidget);
          await t.tap(find.text('Keep editing'));
          await t.pumpAndSettle();
          expect(find.text('Save Sheet'), findsOneWidget);
          await t.ensureVisible(find.text('Save Sheet'));
          await t.tap(find.text('Save Sheet'));
          await t.pumpAndSettle();
          final saved = jsonDecode(requests
              .singleWhere((r) => r.url.path.endsWith('/attendance/batch'))
              .body) as Map;
          expect((saved['attendances'] as List).length, 23,
              reason: 'Save must include full class, not just paginated rows');
          expect(
              (saved['attendances'] as List)
                  .firstWhere((e) => e['student_id'] == 1)['status'],
              'absent');
          expect(find.text('Edit attendance'), findsOneWidget);
          expect(find.text('Save Sheet'), findsNothing);
          await t.pump(const Duration(seconds: 4));
          await t.pumpAndSettle();
        } else {
          await t.tap(first);
          await t.pumpAndSettle();
          expect(find.byType(StudentDetailScreen), findsOneWidget);
          expect(find.byType(AttendanceMonthCalendar), findsOneWidget);
        }
        expect(t.takeException(), isNull);
      },
          () => MockClient((req) async {
                requests.add(req);
                if (req.url.path.endsWith('/classes'))
                  return _json([
                    {'id': 1, 'name': 'Grade 10', 'section': 'A'},
                    if (entry.$1 == 1440)
                      {'id': 2, 'name': 'Grade 10', 'section': 'B'},
                    if (entry.$1 == 1440)
                      {'id': 3, 'name': 'Grade 10', 'section': 'C'},
                  ]);
                if (req.url.path.endsWith('/students')) return _json(students);
                if (req.url.path.endsWith('/attendance/class'))
                  return _json([
                    {'student_id': 1, 'status': 'present'}
                  ]);
                if (req.url.path.endsWith('/attendance/batch'))
                  return _json({});
                if (req.url.path.endsWith('/institution-settings'))
                  return _json({'attendance_mode': 'daily'});
                if (req.url.path.endsWith('/overview'))
                  return _json({
                    'student': students.first,
                    'attendance': {
                      'history': [
                        {'date': '2026-01-04', 'status': 'present'}
                      ]
                    }
                  });
                return _json([]);
              }));
    });
  }
  testWidgets('narrow apply leave opens a bottom sheet with discard guard',
      (t) async {
    t.view.physicalSize = const Size(320, 700);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
          create: (_) => _Auth(false),
          child: MaterialApp(
              theme: ThemeData.dark(),
              builder: (c, child) => MediaQuery(
                  data: MediaQuery.of(c).copyWith(
                      textScaler: const TextScaler.linear(1.8),
                      disableAnimations: true),
                  child: child!),
              home: const AttendanceScreen())));
      await t.pumpAndSettle();
      await t.scrollUntilVisible(find.text('Apply Leave'), 100,
          scrollable: find.byType(Scrollable).first);
      await t.ensureVisible(find.text('Apply Leave'));
      await t.tap(find.text('Apply Leave'));
      await t.pumpAndSettle();
      expect(find.text('Apply Student Leave'), findsOneWidget);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      final reason = find.byType(TextField).last;
      await t.ensureVisible(reason);
      await t.enterText(reason, 'Medical appointment');
      await t.pumpAndSettle();
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(find.text('Unsaved changes'), findsOneWidget);
      await t.tap(find.text('Discard changes'));
      await t.pumpAndSettle();
      expect(find.text('Apply Student Leave'), findsNothing);
      expect(t.takeException(), isNull);
    }, () => MockClient((_) async => _json([])));
  });
}
