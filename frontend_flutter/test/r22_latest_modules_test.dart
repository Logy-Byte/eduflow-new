import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/core/constants.dart';
import 'package:eduflow_app/screens/accounting_screen.dart';
import 'package:eduflow_app/screens/concessions_screen.dart';
import 'package:eduflow_app/screens/substitution_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/eduflow_form_sheet.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import '../tool/design_preview.dart';

class _Auth extends AuthProvider {
  @override
  bool hasPermission(String permission) => true;
}

Future<dynamic> _data(String path,
    {String method = 'GET', Object? body}) async {
  final request = http.Request(
      method, Uri.parse('https://preview.example.invalid/api$path'));
  if (body != null) request.body = jsonEncode(body);
  final response = await previewStressFixtureResponse(request);
  expect(response.statusCode, inInclusiveRange(200, 299),
      reason: '$method $path: ${response.body}');
  return jsonDecode(response.body);
}

Future<void> _mount(WidgetTester t, Widget screen, bool dark) async {
  await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
      create: (_) => _Auth(),
      child: MaterialApp(
          theme: dark ? AppConstants.darkTheme : AppConstants.lightTheme,
          builder: (c, child) => MediaQuery(
              data: MediaQuery.of(c).copyWith(disableAnimations: true),
              child: child!),
          home: screen)));
  await t.pumpAndSettle();
  expect(t.takeException(), isNull);
}

Future<({Map absent, Map period, Map cover})> _availableCover(
    List staff, String date) async {
  for (final raw in staff.whereType<Map>()) {
    final result =
        await _data('/substitutions/absent/${raw['id']}?cover_date=$date');
    final periods = result['periods'] as List;
    for (final period in periods.whereType<Map>()) {
      final options = (period['free_teachers'] as List?) ?? [];
      if (period['already_covered'] != true && options.isNotEmpty) {
        return (absent: raw, period: period, cover: options.first as Map);
      }
    }
  }
  fail(
      'The fictional schedule must contain at least one genuinely available cover.');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(previewStressReset);
  tearDown(previewStressReset);
  test(
      'new fictional module data, local invoice application, cover creation and accounting totals',
      () async {
    final students = await _data('/students') as List;
    final student = students.first;
    final invoices =
        await _data('/fees/invoices?student_id=${student['id']}') as List;
    final invoice = invoices.first;
    final before = invoice['total_amount'] as num;
    final concession = await _data('/fees/concessions', method: 'POST', body: {
      'student_id': student['id'],
      'invoice_id': invoice['id'],
      'kind': 'amount',
      'value': 100,
      'reason': 'Sample local only'
    });
    expect(concession['applied_amount'], 100);
    final after =
        await _data('/fees/invoices?student_id=${student['id']}') as List;
    expect(after.firstWhere((r) => r['id'] == invoice['id'])['total_amount'],
        before - 100);
    final staff = await _data('/users') as List;
    final date = DateTime.now().toIso8601String().split('T').first;
    final candidate = await _availableCover(staff, date);
    final created = await _data('/substitutions', method: 'POST', body: {
      'absent_teacher_id': candidate.absent['id'],
      'cover_date': date,
      'reason': 'Sample local cover',
      'notify': false,
      'covers': [
        {
          'timetable_slot_id': candidate.period['timetable_slot_id'],
          'substitute_teacher_id': candidate.cover['id']
        }
      ]
    }) as List;
    expect(created.single['notified'], false);
    expect(
        (await _data('/substitutions?cover_date=$date') as List)
            .any((r) => r['id'] == created.single['id']),
        true);
    await _data('/substitutions/${created.single['id']}', method: 'DELETE');
    final accounting = await _data('/accounting/day-book/summary');
    expect(accounting['receipts'], greaterThan(0));
    expect(
        (accounting['by_mode'] as Map)
            .values
            .cast<num>()
            .fold<num>(0, (a, b) => a + b),
        accounting['total']);
  });
  testWidgets('actual user creates a concession and cover from shared sheets',
      (t) async {
    t.view.physicalSize = const Size(390, 840);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final students = await _data('/students') as List;
    final staff = await _data('/users') as List;
    final student = students.first;
    Future<void> choose(Finder field, String query, String label) async {
      await t.ensureVisible(field);
      await t.tap(field);
      await t.pumpAndSettle();
      await t.enterText(
          find.byKey(const ValueKey('eduflow-select-search')), query);
      await t.pump();
      await t.tap(find.text(label).last);
      await t.pumpAndSettle();
    }

    await http.runWithClient(() async {
      await _mount(t, const ConcessionsScreen(), false);
      await t.tap(find.byTooltip('Record a concession'));
      await t.pumpAndSettle();
      await choose(
          find.byType(EduFlowSearchSelect<int>),
          student['full_name'].toString(),
          '${student['full_name']} · ${student['roll_number'] ?? ''}');
      final sheet = find.byType(EduFlowFormSheet);
      final fields =
          find.descendant(of: sheet, matching: find.byType(TextFormField));
      await t.ensureVisible(fields.first);
      await t.enterText(fields.first, '5');
      await t.ensureVisible(fields.last);
      await t.enterText(fields.last, 'Actual demo concession');
      await t.pumpAndSettle();
      final record = find.widgetWithText(FilledButton, 'Record');
      await t.ensureVisible(record);
      await t.pumpAndSettle();
      expect(record.hitTestable(), findsOneWidget);
      await t.tap(record);
      await t.pumpAndSettle();
      expect(find.byType(EduFlowFormSheet), findsNothing);
      final saved = await _data('/fees/concessions') as List;
      expect(saved.any((r) => r['reason'] == 'Actual demo concession'), isTrue);
      await t.enterText(find.byType(TextField).first, 'Actual demo concession');
      await t.pumpAndSettle();
      expect(find.text('5% concession · approved'), findsOneWidget);
      await t.tap(find.text('5% concession · approved'));
      await t.pumpAndSettle();
      expect(find.text('Concession details'), findsOneWidget);
      expect(find.text('Actual demo concession'), findsOneWidget);
      expect(find.text('On record only'), findsOneWidget);
      await t.pageBack();
      await t.pumpAndSettle();
      await _mount(t, const SubstitutionScreen(), true);
      await t.tap(find.byTooltip('Arrange cover'));
      await t.pumpAndSettle();
      final today = DateTime.now().toIso8601String().split('T').first;
      final candidate = await _availableCover(staff, today);
      final absentName = candidate.absent['full_name'].toString();
      final coverName = candidate.cover['full_name'].toString();
      await choose(
          find.byType(EduFlowSearchSelect<int>).first, absentName, absentName);
      await t.tap(find.text('Find periods'));
      await t.pumpAndSettle();
      expect(find.textContaining('Period ${candidate.period['period_number']}'),
          findsWidgets);
      // The real dropdown only contains teachers free in the selected slot.
      final available = find.byWidgetPredicate((w) =>
          w is EduFlowSearchSelect<int> &&
          w.items.any((i) => i.value == candidate.cover['id']));
      await choose(available.last, coverName, coverName);
      final saveCover = find.text('Save cover');
      await t.ensureVisible(saveCover);
      await t.pumpAndSettle();
      await t.tap(saveCover);
      await t.pumpAndSettle();
      expect(find.textContaining(coverName), findsWidgets);
      expect(t.takeException(), isNull);
    }, () => MockClient(previewStressFixtureResponse));
  });

  for (final width in [320.0, 390.0, 1200.0]) {
    for (final dark in [false, true]) {
      testWidgets('latest modules populated and shared forms $width dark=$dark',
          (t) async {
        t.view.physicalSize = Size(width, 840);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await http.runWithClient(() async {
          await _mount(t, const ConcessionsScreen(), dark);
          await t.enterText(
              find.byType(TextField).first, 'Sample merit scholarship');
          await t.pumpAndSettle();
          await t.tap(find.byTooltip('Concession actions').first);
          await t.pumpAndSettle();
          await t.tap(find.text('View details'));
          await t.pumpAndSettle();
          expect(find.text('Sample merit scholarship'), findsOneWidget);
          await t.pageBack();
          await t.pumpAndSettle();
          await t.enterText(find.byType(TextField).first, 'not a match');
          await t.pumpAndSettle();
          expect(find.text('No matching concessions'), findsOneWidget);
          await t.enterText(find.byType(TextField).first, '');
          await t.pumpAndSettle();
          await t.tap(find.byTooltip('Record a concession'));
          await t.pumpAndSettle();
          expect(find.byType(EduFlowFormSheet), findsOneWidget);
          expect(find.byType(EduFlowSearchSelect<int>), findsOneWidget);
          await t.tap(find.text('Cancel'));
          await t.pumpAndSettle();
          await _mount(t, const SubstitutionScreen(), dark);
          expect(find.textContaining('covers'), findsWidgets);
          await t.tap(find.byTooltip('Arrange cover'));
          await t.pumpAndSettle();
          expect(find.byType(EduFlowFormSheet), findsOneWidget);
          expect(find.text('Find periods'), findsOneWidget);
          await t.tap(find.text('Cancel'));
          await t.pumpAndSettle();
          await _mount(t, const AccountingScreen(), dark);
          expect(find.text('By payment mode'), findsOneWidget);
          expect(find.text('Download day book'), findsOneWidget);
          expect(t.takeException(), isNull);
        }, () => MockClient(previewStressFixtureResponse));
      });
    }
  }
}
