import 'dart:convert';
import 'package:eduflow_app/screens/promotions_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/eduflow_search_select.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';

class _Owner extends AuthProvider {
  @override
  bool hasPermission(String _) => true;
}

void main() {
  testWidgets(
      'promotion target excludes source and invalidated selections clear',
      (t) async {
    await t.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    int writes = 0;
    await http.runWithClient(() async {
      await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
        create: (_) => _Owner(),
        child: const MaterialApp(home: PromotionsScreen()),
      ));
      await t.pumpAndSettle();
      await t.tap(find.text('Whole class'));
      await t.pumpAndSettle();
      Finder selector(String label) =>
          find.widgetWithText(EduFlowSearchSelect<int>, label);
      Future<void> choose(String label, String option) async {
        await t.tap(selector(label));
        await t.pumpAndSettle();
        await t.tap(find.descendant(
            of: find.byType(Dialog), matching: find.text(option)));
        await t.pumpAndSettle();
      }

      await choose('From class *', 'Grade 1 - A');
      var target = t.widget<EduFlowSearchSelect<int>>(selector('To class *'));
      expect(target.items.map((e) => e.value), isNot(contains(1)));
      expect(target.items.map((e) => e.value), contains(2));
      await choose('To class *', 'Grade 2 - A');
      await choose('From class *', 'Grade 2 - A');
      target = t.widget<EduFlowSearchSelect<int>>(selector('To class *'));
      expect(target.initialValue, isNull);
      expect(target.items.map((e) => e.value), isNot(contains(2)));
      await t.tap(find.text('One student'));
      await t.pumpAndSettle();
      await choose('Student *', 'Sample Student · Grade 1 A');
      target = t.widget<EduFlowSearchSelect<int>>(selector('Target class *'));
      expect(target.items.map((e) => e.value), isNot(contains(1)));
      expect(writes, 0);
      expect(t.takeException(), isNull);
    },
        () => MockClient((request) async {
              if (request.method != 'GET') writes++;
              final path = request.url.path;
              Object data = [];
              if (path.endsWith('/classes'))
                data = [
                  {'id': 1, 'name': 'Grade 1', 'section': 'A'},
                  {'id': 2, 'name': 'Grade 2', 'section': 'A'},
                ];
              if (path.endsWith('/students'))
                data = [
                  {
                    'id': 11,
                    'full_name': 'Sample Student',
                    'class_id': 1,
                    'class_name': 'Grade 1 A',
                    'status': 'active'
                  },
                ];
              if (path.endsWith('/academic-years'))
                data = [
                  {'id': 1, 'name': '2026', 'is_current': true},
                  {'id': 2, 'name': '2027'},
                ];
              if (path.endsWith('/promotions/summary')) data = {};
              return http.Response(jsonEncode(data), 200,
                  headers: {'content-type': 'application/json'});
            }));
  });
}
