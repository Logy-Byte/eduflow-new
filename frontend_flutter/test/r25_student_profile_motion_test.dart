import 'package:eduflow_app/screens/students_screen.dart';
import 'package:eduflow_app/screens/student_detail_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/eduflow_record_title.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import '../tool/design_preview.dart'
    show previewStressFixtureResponse, previewStressReset, previewStressUseRole;

class _Owner extends AuthProvider {
  @override
  bool get isAuthenticated => true;
  @override
  bool hasPermission(String _) => true;
}

void main() {
  for (final width in [320.0, 390.0, 1200.0]) {
    for (final reduce in [false, true]) {
      testWidgets(
          'student name flies from directory to header and summary opens real tabs $width reduce=$reduce',
          (t) async {
        previewStressReset();
        previewStressUseRole('owner');
        addTearDown(previewStressReset);
        t.view.physicalSize = Size(width, 850);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await http.runWithClient(() async {
          await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
            create: (_) => _Owner(),
            child: MaterialApp(
              theme: reduce
                  ? ThemeData.dark(useMaterial3: true)
                  : ThemeData.light(useMaterial3: true),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                    disableAnimations: reduce,
                    textScaler: const TextScaler.linear(1.3)),
                child: child!,
              ),
              home: const StudentsScreen(),
            ),
          ));
          await t.pumpAndSettle();
          final row =
              find.widgetWithText(EduFlowRecordTitle, 'Aarav Sharma (Sample)');
          expect(row, findsOneWidget);
          final source = t.getTopLeft(row);
          final hero = find.byWidgetPredicate(
              (w) => w is Hero && w.tag == 'student-title-1');
          expect(hero, reduce ? findsNothing : findsOneWidget);
          await t.tap(row);
          await t.pump();
          if (!reduce) {
            await t.pump(const Duration(milliseconds: 140));
            expect(t.takeException(), isNull);
          }
          await t.pumpAndSettle();
          expect(find.byType(StudentDetailScreen), findsOneWidget);
          final header =
              find.descendant(of: find.byType(AppBar), matching: row);
          expect(header, findsOneWidget);
          expect(t.getTopLeft(header).dy, lessThan(source.dy));
          final summary =
              find.bySemanticsLabel(RegExp(r'^Attendance,.*View details'));
          await t.ensureVisible(summary);
          await t.tap(summary);
          await t.pumpAndSettle();
          expect(find.text('Attendance Summary'), findsOneWidget);
          await t.pageBack();
          await t.pumpAndSettle();
          expect(row, findsOneWidget);
          expect(t.takeException(), isNull);
        }, () => MockClient(previewStressFixtureResponse));
      });
    }
  }
}
