import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/screens/fees_screen.dart';
import 'package:eduflow_app/widgets/app_shell.dart';
import 'package:eduflow_app/widgets/eduflow_form_sheet.dart';

class _Auth extends AuthProvider {
  @override
  bool hasPermission(String _) => true;
  @override
  bool get isAuthenticated => true;
}

void main() {
  for (final width in [320.0, 390.0, 430.0, 1200.0]) {
    testWidgets(
        'fee action clears bottom nav and View All opens transactions at $width',
        (t) async {
      t.view.physicalSize = Size(width, 780);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final rows = List.generate(
          25,
          (i) => {
                'id': i + 1,
                'student_name': 'Student ${i + 1}',
                'invoice_number': 'INV-${i + 1}',
                'status': i < 4 ? 'paid' : 'pending',
                'total_amount': 9000,
                'due_date': '2026-12-30'
              });
      await http.runWithClient(() async {
        await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
            create: (_) => _Auth(),
            child: MaterialApp(
                home: AppShell(
                    selectedIndex: 8,
                    onDestinationSelected: (_) {},
                    scaffoldKey: GlobalKey<ScaffoldState>(),
                    onDrawerChanged: (_) {},
                    child: const FeesScreen()))));
        await t.pumpAndSettle();
        final action = find.byKey(const ValueKey('fees-primary-action'));
        await t.ensureVisible(action);
        await t.pumpAndSettle();
        final nav = find.byKey(const ValueKey('phone-tab-capsule'));
        if (width < 640) {
          expect(
              t.getRect(action).bottom, lessThanOrEqualTo(t.getRect(nav).top));
        } else {
          expect(t.getRect(action).bottom, lessThanOrEqualTo(780));
        }
        await t.ensureVisible(find.text('View All  ›'));
        await t.pumpAndSettle();
        await t.tap(find.text('View All  ›'));
        await t.pumpAndSettle();
        expect(find.byType(EduFlowDataPage), findsOneWidget);
        expect(find.text('Transactions'), findsOneWidget);
        expect(find.text('Fee structures'), findsNothing);
        expect(t.takeException(), isNull);
      },
          () => MockClient((r) async => http.Response(
              jsonEncode(r.url.path.endsWith('/fees/invoices')
                  ? rows
                  : r.url.path.endsWith('/fees/summary')
                      ? {'pending_amount': 1000}
                      : {}),
              200,
              headers: {'content-type': 'application/json'})));
    });
  }
}
