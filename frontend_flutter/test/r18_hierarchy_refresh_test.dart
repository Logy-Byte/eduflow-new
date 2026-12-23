import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/state/hierarchy_provider.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('coalesced refresh waits and previous campus responses are ignored',
      () async {
    SharedPreferences.setMockInitialValues({});
    final p = HierarchyProvider();
    addTearDown(p.dispose);
    final hold = Completer<http.Response>();
    final calls = <String>[];
    var scope = 1;
    await http.runWithClient(() async {
      p.syncRemoteScope((1, 1, 1));
      final first = p.refreshAll();
      final duplicate = p.refreshAll(force: true);
      expect(identical(first, duplicate), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(calls.length, 8);
      p.syncRemoteScope((1, 1, 2));
      scope = 2;
      expect(p.classes, isEmpty);
      await p.refreshAll(force: true);
      expect(p.classes.single['id'], 2);
      hold.complete(http.Response('[{"id":1}]', 200));
      await first;
      expect(p.classes.single['id'], 2);
      expect(calls.length, 16);
    },
        () => MockClient((r) async {
              calls.add(r.url.path);
              final s = scope;
              return s == 1
                  ? await hold.future
                  : http.Response('[{"id":2}]', 200);
            }));
  });
}
