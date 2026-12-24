import 'dart:convert';
import 'package:intl/intl.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/screens/fees_screen.dart';
import 'package:eduflow_app/screens/accounting_screen.dart';
import 'package:eduflow_app/screens/push_screen.dart';
import 'package:eduflow_app/widgets/domain_dns_card.dart';

class _Admin extends AuthProvider {
  @override
  bool hasPermission(String permission) => true;
  @override
  bool get isAuthenticated => true;
}

http.Response _json(Object data) => http.Response(jsonEncode(data), 200,
    headers: {'content-type': 'application/json'});

Future<void> _mount(WidgetTester t, Widget screen) async {
  t.view.physicalSize = const Size(390, 840);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
      create: (_) => _Admin(), child: MaterialApp(home: screen)));
  await t.pumpAndSettle();
}

void main() {
  testWidgets(
      'partial invoice shows balance and blocks invalid overpay before submit',
      (t) async {
    var writes = 0;
    await http.runWithClient(() async {
      await _mount(t, const FeesScreen());
      await t.tap(find.text('Invoice #INV-1'));
      await t.pumpAndSettle();
      expect(find.text('Balance due'), findsOneWidget);
      expect(find.text('₹6,000'), findsOneWidget);
      await t.ensureVisible(find.text('Collect payment'));
      await t.tap(find.text('Collect payment'));
      await t.pumpAndSettle();
      final field = find.byType(TextField);
      expect(field, findsOneWidget);
      final submit = find.widgetWithText(FilledButton, 'Record Payment');
      await t.enterText(field, '6001');
      await t.pumpAndSettle();
      expect(find.text('The amount still due is ₹6,000.'), findsOneWidget);
      expect(t.widget<FilledButton>(submit).onPressed, isNull);
      await t.enterText(field, '0');
      await t.pumpAndSettle();
      expect(find.text('Enter an amount greater than zero.'), findsOneWidget);
      expect(t.widget<FilledButton>(submit).onPressed, isNull);
      await t.enterText(field, '6000');
      await t.pumpAndSettle();
      expect(t.widget<FilledButton>(submit).onPressed, isNotNull);
      expect(writes, 0);
    },
        () => MockClient((r) async {
              if (r.method != 'GET') writes++;
              if (r.url.path.endsWith('/fees/invoices'))
                return _json([
                  {
                    'id': 1,
                    'invoice_number': 'INV-1',
                    'student_name': 'Synthetic Learner',
                    'total_amount': 9000,
                    'paid_amount': 3000,
                    'status': 'partial',
                    'due_date': '2026-12-20',
                  }
                ]);
              if (r.url.path.endsWith('/fees/summary'))
                return _json({'pending_amount': 6000});
              return _json({'enabled': false});
            }));
  });

  testWidgets('accounting date picker prevents reversing the selected range',
      (t) async {
    final queries = <Map<String, String>>[];
    await http.runWithClient(() async {
      await _mount(t, const AccountingScreen());
      final to = find.byWidgetPredicate(
          (w) => w is Text && (w.data ?? '').startsWith('To '));
      await t.tap(to);
      await t.pumpAndSettle();
      final start = DateTime.parse(queries.first['start']!);
      final end = DateTime.parse(queries.first['end']!);
      final monthDistance =
          (end.year - start.year) * 12 + end.month - start.month;
      InkWell dateCell(DateTime date) {
        final cell = find.byWidgetPredicate((w) =>
            w is Semantics &&
            w.properties.label == DateFormat.yMMMd().format(date));
        return t.widget<InkWell>(
            find.descendant(of: cell, matching: find.byType(InkWell)));
      }

      // The custom date picker enforces bounds in actual visible controls.
      for (var month = 0; month < monthDistance; month++) {
        await t.tap(find.byTooltip('Previous month'));
        await t.pumpAndSettle();
      }
      expect(
          t
              .widget<IconButton>(find.byWidgetPredicate(
                  (w) => w is IconButton && w.tooltip == 'Previous month'))
              .onPressed,
          isNull);
      expect(dateCell(start).onTap, isNotNull);
      if (start.day > 1) {
        expect(dateCell(start.subtract(const Duration(days: 1))).onTap, isNull);
      }
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      final from = find.byWidgetPredicate(
          (w) => w is Text && (w.data ?? '').startsWith('From '));
      await t.tap(from);
      await t.pumpAndSettle();
      for (var month = 0; month < monthDistance; month++) {
        await t.tap(find.byTooltip('Next month'));
        await t.pumpAndSettle();
      }
      expect(
          t
              .widget<IconButton>(find.byWidgetPredicate(
                  (w) => w is IconButton && w.tooltip == 'Next month'))
              .onPressed,
          isNull);
      expect(dateCell(end).onTap, isNotNull);
      if (end.day < DateUtils.getDaysInMonth(end.year, end.month)) {
        expect(dateCell(end.add(const Duration(days: 1))).onTap, isNull);
      }
    },
        () => MockClient((r) async {
              queries.add(r.url.queryParameters);
              return _json({'receipts': 0, 'total': 0, 'voided': 0});
            }));
  });

  testWidgets(
      'push test and direct notification cannot send while server disabled',
      (t) async {
    var writes = 0;
    await http.runWithClient(() async {
      await _mount(t, const PushScreen());
      await t.tap(find.text('Send'));
      await t.pumpAndSettle();
      expect(find.text('Push is off on this server'), findsOneWidget);
      final test = find.widgetWithText(FilledButton, 'Send test');
      final personal = find.widgetWithText(FilledButton, 'Send notification');
      await t.ensureVisible(test);
      expect(t.widget<FilledButton>(test).onPressed, isNull);
      await t.ensureVisible(personal);
      expect(t.widget<FilledButton>(personal).onPressed, isNull);
      expect(writes, 0);
    },
        () => MockClient((r) async {
              if (r.method != 'GET') writes++;
              return _json(r.url.path.endsWith('/push/status')
                  ? {'configured': false}
                  : []);
            }));
  });

  testWidgets(
      'custom domain removal requires confirmation and edit cannot clear it',
      (t) async {
    var writes = 0;
    await http.runWithClient(() async {
      await _mount(t,
          const Scaffold(body: SingleChildScrollView(child: DomainDnsCard())));
      final remove = find.text('Remove');
      await t.ensureVisible(remove);
      await t.tap(remove);
      await t.pumpAndSettle();
      expect(find.text('Remove custom domain?'), findsOneWidget);
      await t.tap(find.text('Cancel'));
      await t.pumpAndSettle();
      expect(writes, 0);
      await t.ensureVisible(find.text('Edit'));
      await t.tap(find.text('Edit'));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextFormField), '');
      await t.pumpAndSettle();
      await t.ensureVisible(find.text('Save'));
      await t.tap(find.text('Save'));
      await t.pumpAndSettle();
      expect(find.text('Enter a custom domain'), findsOneWidget);
      expect(writes, 0);
    },
        () => MockClient((r) async {
              if (r.method != 'GET') writes++;
              return _json({
                'subdomain': 'fiction',
                'subdomain_host': 'fiction.example.invalid',
                'custom_domain': 'portal.example.invalid',
                'dns_verified': false,
                'cname_target': 'fiction.example.invalid',
                'txt_host': '_verify.portal.example.invalid',
                'txt_value': 'demo',
              });
            }));
  });
}
