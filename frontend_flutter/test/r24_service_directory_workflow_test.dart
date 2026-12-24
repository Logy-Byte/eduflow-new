import 'dart:convert';

import 'package:eduflow_app/screens/health_records_screen.dart';
import 'package:eduflow_app/screens/inventory_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

class _Auth extends AuthProvider {
  _Auth(this.manage);
  final bool manage;
  @override
  bool hasPermission(String _) => manage;
}

http.Response _json(Object value) => http.Response(jsonEncode(value), 200,
    headers: {'content-type': 'application/json'});

Future<void> _mount(WidgetTester t, Widget child, bool manage) async {
  t.view.physicalSize = const Size(320, 820);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
      create: (_) => _Auth(manage), child: MaterialApp(home: child)));
  await t.pumpAndSettle();
}

void main() {
  for (final manage in [true, false]) {
    testWidgets(
        'health lists 23 students before loading selected facts, manage=$manage',
        (t) async {
      final fetched = <String>[];
      await http.runWithClient(() async {
        await _mount(t, const HealthRecordsScreen(), manage);
        expect(fetched, isEmpty);
        expect(find.text('Page 1 / 3'), findsOneWidget);
        await t.tap(find.byTooltip('Next page'));
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('Next page'));
        await t.pumpAndSettle();
        expect(find.text('Page 3 / 3'), findsOneWidget);
        await t.tap(find.text('Student 21'));
        await t.pumpAndSettle();
        expect(fetched.single, endsWith('/health/students/21'));
        expect(find.byType(TextField), findsWidgets);
        await t.tap(find.text('Clinic check 21'));
        await t.pumpAndSettle();
        expect(find.text('Health record'), findsOneWidget);
        expect(find.text('Delete'), manage ? findsOneWidget : findsNothing);
        expect(find.text('Private note 21'), findsOneWidget);
        await t.pageBack();
        await t.pumpAndSettle();
        await t.pageBack();
        await t.pumpAndSettle();
        expect(find.text('Page 3 / 3'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
          () => MockClient((request) async {
                final path = request.url.path;
                if (path.endsWith('/students')) {
                  return _json(List.generate(
                      23,
                      (i) => {
                            'id': i + 1,
                            'full_name': 'Student ${i + 1}',
                            'class_name': 'Grade 2 A'
                          }));
                }
                if (path.contains('/health/students/')) {
                  fetched.add(path);
                  return _json([
                    {
                      'id': 8,
                      'title': 'Clinic check 21',
                      'kind': 'clinic_visit',
                      'details': 'Private note 21'
                    }
                  ]);
                }
                return _json([]);
              }));
    });
    testWidgets(
        'inventory detail and row offer same allowed actions manage=$manage',
        (t) async {
      await http.runWithClient(() async {
        await _mount(t, const InventoryScreen(), manage);
        await t.tap(find.text('Item 1'));
        await t.pumpAndSettle();
        expect(find.text('Inventory item'), findsOneWidget);
        expect(find.text('Hand out'), manage ? findsOneWidget : findsNothing);
        expect(find.text('Edit'), manage ? findsOneWidget : findsNothing);
        expect(find.text('Delete'), manage ? findsOneWidget : findsNothing);
        expect(t.takeException(), isNull);
      },
          () => MockClient((request) async {
                if (request.url.path.endsWith('/inventory/items')) {
                  return _json(List.generate(
                      20,
                      (i) => {
                            'id': i + 1,
                            'name': 'Item ${i + 1}',
                            'category': 'Supplies',
                            'available': 20,
                            'quantity': 20,
                            'unit': 'unit'
                          }));
                }
                return _json([]);
              }));
    });
  }
}
