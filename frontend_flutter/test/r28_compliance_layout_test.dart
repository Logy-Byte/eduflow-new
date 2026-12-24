import 'dart:convert';
import 'package:eduflow_app/screens/compliance_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

class _Auth extends AuthProvider {
  @override
  bool hasPermission(String _) => true;
}

void main() {
  for (final width in [390.0, 1280.0]) {
    testWidgets('compliance enrolment actual data is readable at $width',
        (t) async {
      t.view.physicalSize = Size(width, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await http.runWithClient(() async {
        await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
            create: (_) => _Auth(),
            child: const MaterialApp(home: ComplianceScreen())));
        await t.pumpAndSettle();
        await t.tap(find.text('UDISE+ export'));
        await t.pumpAndSettle();
        if (width >= 1000) {
          expect(find.text('Boys'), findsOneWidget);
          expect(find.text('Girls'), findsOneWidget);
          final grade = find.text('QA class 1');
          expect(grade, findsOneWidget);
          final header = find.text('Class');
          expect(header, findsOneWidget);
          expect(t.getTopLeft(grade).dx, closeTo(t.getTopLeft(header).dx, 1));
          expect(t.getTopLeft(grade).dx, greaterThanOrEqualTo((width - 960) / 2));
          expect(t.getRect(find.text('Other')).right,
              lessThanOrEqualTo((width + 960) / 2));
          final next = find.byTooltip('Next page');
          await t.scrollUntilVisible(next, 240,
              scrollable: find.byType(Scrollable).last);
          await t.pumpAndSettle();
          await t.tap(next);
          await t.pumpAndSettle();
          expect(find.text('QA class 21'), findsOneWidget);
        } else {
          expect(
              find.textContaining('QA class 1 · 20 students'), findsOneWidget);
          expect(find.text('Boys'), findsNothing);
        }
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async => http.Response(
              jsonEncode(r.url.path.endsWith('/rollup')
                  ? {
                      'enrolment': {
                        'classes': List.generate(
                            24,
                            (i) => {
                                  'class_name': 'QA class ${i + 1}',
                                  'total': 20,
                                  'male': 9,
                                  'female': 10,
                                  'other': 1
                                })
                      }
                    }
                  : {}),
              200,
              headers: {'content-type': 'application/json'})));
    });
  }
}
