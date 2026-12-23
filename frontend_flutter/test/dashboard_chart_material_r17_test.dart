import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;
import 'package:eduflow_app/screens/dashboard_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/dashboard_chart_material.dart';
import 'package:eduflow_app/widgets/dashboard_class_trend.dart';
import 'package:eduflow_app/widgets/dashboard_reference_scene.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

void main() {
  test('rounded cylindrical bar lights its face without moving data bounds',
      () async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const bounds = Rect.fromLTRB(12, 18, 42, 75);
    DashboardChartMaterial.bar(canvas, bounds, const Color(0xff2563eb));
    final picture = recorder.endRecording();
    final image = await picture.toImage(64, 96);
    final raw = (await image.toByteData())!;
    int channel(int x, int y, int c) => raw.getUint8((y * 64 + x) * 4 + c);
    // Unpainted above/below or next to the declared quantitative bar.
    expect(channel(27, 17, 3), 0);
    expect(channel(27, 75, 3), 0);
    expect(channel(11, 45, 3), 0);
    expect(channel(42, 45, 3), 0);
    expect(channel(24, 45, 3), 255);
    expect(channel(18, 45, 0), greaterThan(channel(39, 45, 0)));
    image.dispose();
    picture.dispose();
  });

  testWidgets('return to retained Dashboard fetches once after pill settles',
      (t) async {
    t.view.physicalSize = const Size(390, 820);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    int calls = 0;
    final response = Completer<http.Response>();
    var active = true;
    late StateSetter change;
    http.Response overview(int rate) => http.Response(
          jsonEncode({
            'kpis': {
              'total_students': 45,
              'total_teachers': 7,
              'total_classes': 6,
              'today_attendance_percent': rate,
            },
            'recent_notices': [],
            'upcoming_exams': [],
          }),
          200,
        );
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider(
          create: (_) => AuthProvider(),
          child: MaterialApp(home: StatefulBuilder(builder: (context, set) {
            change = set;
            return TickerMode(
                enabled: active, child: DashboardScreen(onNavigate: (_) {}));
          }))));
      await t.pumpAndSettle();
      final gauge = find.byKey(const ValueKey('attendance-speedometer'));
      final scene = find.byType(DashboardReferenceScene);
      expect(calls, 1);
      expect(find.text('73%'), findsOneWidget);
      final state = t.state(find.byType(DashboardScreen));
      change(() => active = false);
      await t.pump();
      final initial = t.widget<DashboardReferenceScene>(scene).motion.value;
      await t.pump(const Duration(milliseconds: 500));
      expect(t.widget<DashboardReferenceScene>(scene).motion.value, initial);
      change(() => active = true);
      await t.pump();
      await t.pump(const Duration(milliseconds: 200));
      expect(t.widget<DashboardReferenceScene>(scene).motion.value, initial);
      expect(calls, 1);
      expect(find.text('73%'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 200));
      expect(calls, 2);
      expect(find.text('73%'), findsOneWidget);
      expect(gauge, findsOneWidget);
      expect(t.state(find.byType(DashboardScreen)), same(state));
      // Rapid retaps cannot trigger a concurrent overview.
      change(() => active = false);
      await t.pump();
      change(() => active = true);
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(calls, 2);
      response.complete(overview(81));
      await t.pump();
      await t.pumpAndSettle();
      expect(find.text('81%'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    },
        () => MockClient((r) async {
              if (!r.url.path.endsWith('/dashboard/overview')) {
                return http.Response('[]', 200);
              }
              calls++;
              if (calls == 1) return overview(73);
              return await response.future;
            }));
  });
  testWidgets('quiet class trend refresh retains actual selected date and plot',
      (t) async {
    var active = true;
    late StateSetter change;
    int calls = 0;
    final refreshed = Completer<http.Response>();
    http.Response result(int earlier, int latest) => http.Response(
        jsonEncode({
          'attendance': {
            'recent_dates': [
              {
                'date': '2026-12-01',
                'present': earlier,
                'absent': 2,
                'late': 1
              },
              {'date': '2026-12-02', 'present': latest, 'absent': 1, 'late': 2}
            ]
          }
        }),
        200);
    await http.runWithClient(() async {
      await t.pumpWidget(MaterialApp(
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: child!),
          home: Scaffold(body: StatefulBuilder(builder: (ctx, set) {
            change = set;
            return TickerMode(
                enabled: active,
                child: const DashboardClassTrend(classes: [
                  {'id': 1, 'name': 'Class A'}
                ]));
          }))));
      await t.pumpAndSettle();
      expect(find.text('8 present'), findsOneWidget);
      expect(calls, 1);
      change(() => active = false);
      await t.pump();
      change(() => active = true);
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      expect(calls, 1);
      expect(find.text('8 present'), findsOneWidget);
      await t.pump(const Duration(milliseconds: 200));
      expect(calls, 2);
      expect(find.text('8 present'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      // Select a historical date while the background request is still pending.
      final slider = find.byKey(const ValueKey('attendance-jelly-slider'));
      await t.tapAt(t.getTopLeft(slider) + const Offset(12, 24));
      await t.pumpAndSettle();
      expect(find.text('5 present'), findsOneWidget);
      refreshed.complete(result(6, 9));
      await t.pumpAndSettle();
      expect(find.text('6 present'), findsOneWidget);
      expect(find.text('9 present'), findsNothing);
      expect(calls, 2);
      expect(t.takeException(), isNull);
    },
        () => MockClient((r) async {
              calls++;
              if (calls == 1) return result(5, 8);
              return await refreshed.future;
            }));
  });
}
