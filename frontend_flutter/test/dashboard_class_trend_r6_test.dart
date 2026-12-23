import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:eduflow_app/widgets/dashboard_class_trend.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';

void main() {
  final first = {'id': 1, 'name': 'Class A'};
  final second = {'id': 2, 'name': 'Class B'};
  http.Response response(int n) => http.Response(
      jsonEncode({
        'attendance': {
          'recent_dates': [
            {'date': '2026-12-01', 'present': n, 'absent': 2, 'late': 1}
          ]
        }
      }),
      200,
      headers: {'content-type': 'application/json'});
  testWidgets(
      'automatic first class, actual selector and removed class recovery',
      (t) async {
    final requests = <int>[];
    await http.runWithClient(() async {
      Future<void> pump(List<dynamic> classes) async {
        await t.pumpWidget(MaterialApp(
            home: Scaffold(body: DashboardClassTrend(classes: classes))));
        await t.pumpAndSettle();
      }

      await pump([]);
      expect(requests, isEmpty);
      expect(find.text('No classes available yet.'), findsOneWidget);
      await pump([first, second]);
      expect(requests, [1]);
      expect(find.text('11 present'), findsOneWidget);
      await t.tap(find.byType(EduFlowSearchSelect<int>));
      await t.pumpAndSettle();
      await t.tap(find.text('Class B').last);
      await t.pumpAndSettle();
      expect(requests, [1, 2]);
      expect(find.text('12 present'), findsOneWidget);
      await pump([second, first]);
      expect(requests, [1, 2]);
      await pump([first]);
      expect(requests, [1, 2, 1]);
      expect(find.text('11 present'), findsOneWidget);
      await pump([]);
      expect(find.text('No classes available yet.'), findsOneWidget);
    },
        () => MockClient((r) async {
              final id =
                  int.parse(r.url.pathSegments[r.url.pathSegments.length - 2]);
              requests.add(id);
              return response(10 + id);
            }));
  });
  testWidgets('stale automatic response never replaces newer selection',
      (t) async {
    final pending = Completer<http.Response>();
    await http.runWithClient(() async {
      await t.pumpWidget(MaterialApp(
          home: Scaffold(body: DashboardClassTrend(classes: [first, second]))));
      await t.pump();
      await t.tap(find.byType(EduFlowSearchSelect<int>));
      await t.pump(const Duration(milliseconds: 400));
      await t.tap(find.text('Class B').last);
      await t.pumpAndSettle();
      expect(find.text('22 present'), findsOneWidget);
      pending.complete(response(99));
      await t.pumpAndSettle();
      expect(find.text('99 present'), findsNothing);
      expect(find.text('22 present'), findsOneWidget);
    },
        () => MockClient((r) async => r.url.path.contains('/1/overview')
            ? await pending.future
            : response(22)));
  });
}
