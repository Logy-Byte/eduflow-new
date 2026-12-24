import 'dart:convert';

import 'package:eduflow_app/screens/bells_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:eduflow_app/widgets/eduflow_icon_map.dart';
import 'package:eduflow_app/widgets/module_directory_row.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

class _Auth extends AuthProvider {
  @override
  bool hasPermission(String key) => key == 'students.manage';
}

http.Response _json(Object data) => http.Response(jsonEncode(data), 200,
    headers: {'content-type': 'application/json'});

final _schedules = List.generate(
  24,
  (i) => {
    'id': i + 1,
    'name': 'Schedule ${i + 1}',
    'periods': [
      {'seq': 1, 'label': 'Morning bell', 'start': '09:00', 'end': '09:30'},
    ],
  },
);
final _rotations = List.generate(
  24,
  (i) => {
    'id': i + 1,
    'name': 'Rotation ${i + 1}',
    'weeks': ['A', 'B'],
    'starts_on': '2030-01-01',
  },
);

Future<http.Response> _request(http.Request request) async {
  expect(request.method, 'GET');
  if (request.url.path.endsWith('/bells/schedules')) return _json(_schedules);
  if (request.url.path.endsWith('/bells/rotations')) return _json(_rotations);
  return _json({
    'schedule': _schedules.first,
    'rotation': {'week': 'A'},
  });
}

Rect _cardRect(WidgetTester t, String title) => t.getRect(find
    .ancestor(of: find.text(title), matching: find.byType(ModuleDirectoryRow))
    .first);

void main() {
  test('combined school bell and rotation symbol is unique', () {
    expect(eduFlowGlyphs[Icons.notifications_paused_outlined], 'BellRotation');
    expect(
        eduFlowGlyphs[Icons.notifications_none_rounded], isNot('BellRotation'));
    expect(eduFlowGlyphs[Icons.schedule_rounded], isNot('BellRotation'));
    expect(eduFlowGlyphs[Icons.autorenew_rounded], isNot('BellRotation'));
  });

  for (final width in [390.0, 768.0, 1280.0]) {
    testWidgets('bell and rotation cards adapt at ${width.toInt()} logical px',
        (t) async {
      t.view.physicalSize = Size(width, 840);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await http.runWithClient(() async {
        await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
            create: (_) => _Auth(),
            child: const MaterialApp(home: BellsScreen())));
        await t.pumpAndSettle();
        expect(find.byKey(const ValueKey('eduflow-vector-BellRotation')),
            findsOneWidget);
        for (final tab in ['Schedules', 'Rotations']) {
          if (tab == 'Rotations') {
            await t.tap(find.text('Rotations'));
            await t.pumpAndSettle();
          }
          final prefix = tab == 'Schedules' ? 'Schedule' : 'Rotation';
          final a = _cardRect(t, '$prefix 1');
          final b = _cardRect(t, '$prefix 2');
          if (width < 700) {
            expect(b.top, greaterThan(a.top));
            expect(a.width, closeTo(b.width, 1));
          } else {
            expect(b.top, closeTo(a.top, 1));
            expect(b.left, greaterThanOrEqualTo(a.right));
            expect(a.width, closeTo(b.width, 1));
            expect(a.width, lessThan(width / 2));
          }
          expect(t.takeException(), isNull);
        }
      }, () => MockClient(_request));
    });
  }

  testWidgets('compound glyph paints at icon size without a placeholder',
      (t) async {
    await t.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: Center(
                child: EduFlowIcon(Icons.notifications_paused_outlined,
                    size: 24)))));
    final glyph = find.byKey(const ValueKey('eduflow-vector-BellRotation'));
    expect(glyph, findsOneWidget);
    expect(t.getSize(glyph), const Size(24, 24));
    expect(t.takeException(), isNull);
  });
}
