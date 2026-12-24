import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/screens/saved_reports_screen.dart';
import 'package:eduflow_app/screens/missing_documents_screen.dart';
import 'package:eduflow_app/screens/student_detail_screen.dart';
import 'package:eduflow_app/screens/teacher_detail_screen.dart';
import 'package:eduflow_app/widgets/module_directory_row.dart';

class _Auth extends AuthProvider {
  final bool manage;
  _Auth(this.manage);
  @override
  bool hasPermission(String _) => manage;
}

Widget _host(Widget child, bool dark, {bool manage = true}) =>
    ChangeNotifierProvider<AuthProvider>(
      create: (_) => _Auth(manage),
      child: MaterialApp(
        theme: dark ? AppConstants.darkTheme : AppConstants.lightTheme,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: child,
      ),
    );

http.Response _response(Object value) => http.Response(jsonEncode(value), 200,
    headers: {'content-type': 'application/json'});

Future<void> _pageTwo(WidgetTester t) async {
  final list = find.byType(ListView).first;
  await t.scrollUntilVisible(find.byTooltip('Next page'), 450,
      scrollable: find.descendant(of: list, matching: find.byType(Scrollable)));
  await t.pumpAndSettle();
  await t.ensureVisible(find.byTooltip('Next page'));
  await t.tap(find.byTooltip('Next page'));
  await t.pumpAndSettle();
}

void main() {
  for (final width in [320.0, 390.0]) {
    final dark = width == 390;
    testWidgets('saved reports 25 rows page two and nested actions $width',
        (t) async {
      t.view.physicalSize = Size(width, 850);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final records = List.generate(
          25,
          (i) => {
                'id': i + 1,
                'name': 'Saved view ${i + 1}',
                'report_type': 'students',
                'filters': {'status': 'active'},
                'is_shared': false,
              });
      final deletes = <String>[];
      final writes = <String>[];
      await http.runWithClient(() async {
        await t.pumpWidget(_host(const SavedReportsScreen(), dark));
        await t.pumpAndSettle();
        expect(find.text('Records: 25'), findsOneWidget);
        await _pageTwo(t);
        expect(find.text('Saved view 21'), findsOneWidget);
        await t.tap(find.text('Saved view 21'));
        await t.pumpAndSettle();
        expect(find.text('Saved report details'), findsOneWidget);
        expect(find.text('Edit'), findsOneWidget);
        expect(find.text('CSV'), findsOneWidget);
        expect(find.text('Delete'), findsOneWidget);
        await t.tap(find.text('Edit'));
        await t.pumpAndSettle();
        expect(find.text('Edit saved report'), findsOneWidget);
        expect(writes, isEmpty);
        Navigator.of(t.element(find.text('Edit saved report'))).pop();
        await t.pumpAndSettle();
        await t.tap(find.text('Saved view 21'));
        await t.pumpAndSettle();
        await t.tap(find.text('Delete'));
        await t.pumpAndSettle();
        expect(find.text('Delete this saved report?'), findsOneWidget);
        expect(deletes, isEmpty);
        await t.tap(find.widgetWithText(FilledButton, 'Delete'));
        await t.pumpAndSettle();
        expect(deletes.single, endsWith('/saved-reports/21'));
        expect(find.text('Records: 24'), findsOneWidget);
        expect(find.text('Saved view 21'), findsNothing);
        expect(find.text('Saved view 22'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async {
                if (r.method == 'DELETE') {
                  deletes.add(r.url.path);
                  records.removeWhere(
                      (m) => m['id'] == int.parse(r.url.pathSegments.last));
                  return _response({'ok': true});
                }
                if (r.method == 'PUT' || r.method == 'POST')
                  writes.add(r.url.path);
                if (r.url.path.endsWith('/saved-reports'))
                  return _response(records);
                return _response([]);
              }));
    });
    testWidgets(
        'missing documents 25 records and immutable nested details $width',
        (t) async {
      t.view.physicalSize = Size(width, 850);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await http.runWithClient(() async {
        await t.pumpWidget(_host(const MissingDocumentsScreen(), dark));
        await t.pumpAndSettle();
        expect(find.text('25 records missing documents'), findsOneWidget);
        await _pageTwo(t);
        expect(find.text('Learner 21'), findsOneWidget);
        await t.tap(find.text('Learner 21'));
        await t.pumpAndSettle();
        expect(find.text('Document requirements'), findsOneWidget);
        expect(find.text('Birth certificate'), findsOneWidget);
        expect(find.text('Edit'), findsNothing);
        expect(find.text('Delete'), findsNothing);
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async {
                if (r.url.path.endsWith('/admissions/missing')) {
                  return _response(List.generate(
                      25,
                      (i) => {
                            'id': i + 1,
                            'student_name': 'Learner ${i + 1}',
                            'roll_number': 'R${i + 1}',
                            'missing': ['Birth certificate'],
                          }));
                }
                return _response([]);
              }));
    });
  }
  for (final manage in [true, false]) {
    testWidgets(
        'student and faculty details gate archive action manage=$manage',
        (t) async {
      t.view.physicalSize = const Size(320, 850);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final mutations = <String>[];
      await http.runWithClient(() async {
        await t.pumpWidget(_host(
            const StudentDetailScreen(
                studentId: 1,
                title: 'Learner',
                canManage: true,
                classes: [
                  {'id': 1, 'name': 'Grade 1'}
                ]),
            false,
            manage: manage));
        await t.pumpAndSettle();
        expect(find.byTooltip('Delete / archive'),
            manage ? findsOneWidget : findsNothing);
        expect(find.byTooltip('Refresh'), findsNothing);
        if (manage) {
          await t.tap(find.byTooltip('Delete / archive'));
          await t.pumpAndSettle();
          expect(find.text('Archive student?'), findsOneWidget);
          await t.tap(find.text('Cancel'));
          await t.pumpAndSettle();
        }
        expect(mutations, isEmpty);
        await t.pumpWidget(const SizedBox());
        await t.pumpAndSettle();
        await t.pumpWidget(_host(
            const TeacherDetailScreen(
                teacherId: 1, title: 'Teacher', canManage: true),
            true,
            manage: manage));
        await t.pumpAndSettle();
        expect(find.byTooltip('Delete / archive'),
            manage ? findsOneWidget : findsNothing);
        expect(find.byTooltip('Refresh'), findsNothing);
        if (manage) {
          await t.tap(find.byTooltip('Delete / archive'));
          await t.pumpAndSettle();
          expect(find.text('Archive faculty?'), findsOneWidget);
          await t.tap(find.text('Cancel'));
          await t.pumpAndSettle();
        }
        expect(mutations, isEmpty);
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async {
                if (r.method != 'GET') mutations.add(r.url.path);
                if (r.url.path.endsWith('/students/1/overview')) {
                  return _response({
                    'student': {
                      'id': 1,
                      'full_name': 'Learner',
                      'class_id': 1,
                      'status': 'active'
                    }
                  });
                }
                if (r.url.path.endsWith('/teachers/1/overview')) {
                  return _response({
                    'teacher': {
                      'id': 1,
                      'full_name': 'Teacher',
                      'status': 'active'
                    }
                  });
                }
                return _response([]);
              }));
    });
  }
}
