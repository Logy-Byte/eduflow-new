import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:eduflow_app/widgets/eduflow_icon.dart';
import 'package:eduflow_app/widgets/eduflow_icon_map.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('sidebar glyphs distinguish all actual destinations', () {
    final names = AppShell.destinations
        .map((item) =>
            eduFlowGlyphs[item.icon] ?? item.icon.codePoint.toString())
        .toList();
    expect(names.toSet().length, names.length);
  });

  testWidgets('attendance, corrections and revaluations have distinct glyphs',
      (t) async {
    final items = AppShell.destinations
        .where((i) => ['Attendance', 'Attendance fixes', 'Revaluations']
            .contains(i.title))
        .toList();
    expect(items.length, 3);
    expect(items.map((i) => eduFlowGlyphs[i.icon]).toSet().length, 3);
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Row(
      children: [for (final item in items) EduFlowIcon(item.icon)],
    ))));
    await t.pumpAndSettle();
    expect(
        find.byKey(const ValueKey('eduflow-vector-CheckList')), findsOneWidget);
    expect(find.byKey(const ValueKey('eduflow-vector-AttendanceCorrection')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('eduflow-vector-ClipboardPen')),
        findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
