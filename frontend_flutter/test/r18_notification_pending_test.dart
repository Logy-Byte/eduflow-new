import 'dart:async';
import 'dart:convert';
import 'package:eduflow_app/screens/notification_policy_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/eduflow_spring_switch.dart';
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
  for (final fail in [false, true]) {
    testWidgets('policy shows immediate pending toggle, reconciles fail=$fail',
        (t) async {
      t.view.physicalSize = const Size(320, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      final pending = Completer<http.Response>();
      final writes = <Object?>[];
      var enabled = true;
      var reads = 0;
      await http.runWithClient(() async {
        await t.pumpWidget(ChangeNotifierProvider<AuthProvider>(
          create: (_) => _Owner(),
          child: const MaterialApp(home: NotificationPolicyScreen()),
        ));
        await t.pumpAndSettle();
        await t.tap(find.text('Attendance event'));
        await t.pumpAndSettle();
        await t.tap(find.byTooltip('Edit notification policy'));
        await t.pumpAndSettle();
        final toggle = find.byType(EduFlowSpringSwitchTile);
        expect(t.widget<EduFlowSpringSwitchTile>(toggle).value, isTrue);
        await t.ensureVisible(toggle);
        await t.tap(toggle);
        await t.pump();
        expect(t.widget<EduFlowSpringSwitchTile>(toggle).value, isFalse);
        expect(t.widget<EduFlowSpringSwitchTile>(toggle).onChanged, isNull);
        expect(find.text('Saving changes…'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        await t.tap(toggle);
        await t.pump();
        expect(writes.length, 1);
        pending.complete(fail
            ? http.Response('{"detail":"Policy update denied"}', 403)
            : http.Response('{}', 200));
        await t.pumpAndSettle();
        expect(t.widget<EduFlowSpringSwitchTile>(toggle).value, fail);
        expect(t.widget<EduFlowSpringSwitchTile>(toggle).onChanged, isNotNull);
        expect(find.text('Saving changes…'), findsNothing);
        expect(writes, [
          {
            'events': {
              'attendance': {'enabled': false}
            }
          }
        ]);
        expect(reads, fail ? 1 : 2);
        expect(t.takeException(), isNull);
      },
          () => MockClient((request) async {
                if (request.method == 'PATCH') {
                  final body = jsonDecode(request.body) as Map;
                  writes.add(body);
                  if (!fail)
                    enabled = body['events']['attendance']['enabled'] as bool;
                  return pending.future;
                }
                reads++;
                return http.Response(
                    jsonEncode({
                      'events': {
                        'attendance': {
                          'label': 'Attendance event',
                          'enabled': enabled,
                          'roles': ['parent'],
                          'channels': ['email'],
                          'severity': 'normal',
                        }
                      },
                      'channels': ['email'],
                      'severities': ['normal'],
                      'roles': ['parent'],
                    }),
                    200);
              }));
    });
  }
}
