import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/screens/classes_screen.dart';
import 'package:eduflow_app/widgets/record_feedback_motion.dart';
import 'package:eduflow_app/widgets/rounded_expandable_search.dart';

class _AcademicAuth extends AuthProvider {
  @override
  bool hasPermission(String permission) => false;
}

void main() {
  testWidgets(
      'feedback only animates on success token, removing blocks interaction',
      (t) async {
    var clicks = 0;
    Future<void> pump(int revision, bool removing,
        {bool reduced = false}) async {
      await t.pumpWidget(MaterialApp(
          builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: reduced),
              child: child!),
          home: Scaffold(
              body: RecordFeedbackMotion(
                  key: const ValueKey('record'),
                  shineRevision: revision,
                  removing: removing,
                  child: TextButton(
                      onPressed: () => clicks++,
                      child: const Text('Record'))))));
    }

    await pump(0, false);
    await t.pumpAndSettle();
    await t.tap(find.text('Record'));
    expect(clicks, 1);
    await pump(1, false);
    await t.pump(const Duration(milliseconds: 150));
    expect(
        find.descendant(
            of: find.byType(RecordFeedbackMotion),
            matching: find.byType(CustomPaint)),
        findsWidgets);
    await t.pumpAndSettle();
    expect(t.binding.hasScheduledFrame, false);
    await pump(1, true);
    await t.pump(const Duration(milliseconds: 120));
    final ignore = t.widget<IgnorePointer>(find
        .descendant(
            of: find.byType(RecordFeedbackMotion),
            matching: find.byType(IgnorePointer))
        .first);
    expect(ignore.ignoring, isTrue);
    await t.pumpAndSettle();
    final opacity = t.widget<Opacity>(find
        .descendant(
            of: find.byType(RecordFeedbackMotion),
            matching: find.byType(Opacity))
        .first);
    expect(opacity.opacity, 0);
    await pump(2, false, reduced: true);
    await t.pumpAndSettle();
    final ctx = t.element(find.byType(RecordFeedbackMotion));
    expect(RecordFeedbackMotion.removalDelay(ctx), Duration.zero);
    expect(t.takeException(), isNull);
  });
  testWidgets('class and subject body searches filter actual records',
      (t) async {
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
          create: (_) => _AcademicAuth(),
          child: const MaterialApp(home: ClassesScreen())));
      await t.pumpAndSettle();
      expect(find.text('Grade 10'), findsOneWidget);
      expect(
          find.descendant(
              of: find.byType(RecordFeedbackMotion),
              matching: find.text('Grade 8')),
          findsOneWidget);
      await t.enterText(
          find
              .descendant(
                  of: find.byType(RoundedExpandableSearch),
                  matching: find.byType(TextField))
              .first,
          'Grade 8');
      await t.pumpAndSettle();
      expect(find.text('Grade 10'), findsNothing);
      expect(
          find.descendant(
              of: find.byType(RecordFeedbackMotion),
              matching: find.text('Grade 8')),
          findsOneWidget);
      await t.tap(find.text('Subjects'));
      await t.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byType(RecordFeedbackMotion),
              matching: find.text('Science')),
          findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      await t.enterText(
          find
              .descendant(
                  of: find.byType(RoundedExpandableSearch),
                  matching: find.byType(TextField))
              .first,
          'Science');
      await t.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byType(RecordFeedbackMotion),
              matching: find.text('Science')),
          findsOneWidget);
      expect(find.text('English'), findsNothing);
      expect(t.takeException(), isNull);
    },
        () => MockClient((r) async {
              final records = r.url.path.endsWith('/classes')
                  ? [
                      {
                        'id': 1,
                        'name': 'Grade 10',
                        'section': 'A',
                        'capacity': 40
                      },
                      {
                        'id': 2,
                        'name': 'Grade 8',
                        'section': 'A',
                        'capacity': 30
                      }
                    ]
                  : r.url.path.endsWith('/subjects')
                      ? [
                          {'id': 4, 'name': 'Science'},
                          {'id': 5, 'name': 'English'}
                        ]
                      : [];
              return http.Response(jsonEncode(records), 200,
                  headers: {'content-type': 'application/json'});
            }));
  });
}
