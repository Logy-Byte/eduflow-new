import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'package:eduflow_app/core/api_service.dart';

void main() {
  late int expired;

  setUp(() {
    expired = 0;
    ApiService().onSessionExpired = () => expired++;
  });

  Future<T> withStatus<T>(int status, Future<T> Function() body,
      {String text = '{"detail":"x"}'}) {
    return http.runWithClient(
      body,
      () => MockClient((_) async => http.Response(text, status)),
    );
  }

  test('401 on a signed-in request ends the session and says so', () async {
    ApiService().setSession(token: 't', slug: 's');
    await withStatus(401, () async {
      await expectLater(
        ApiService().get('/students'),
        throwsA(isA<ApiException>().having(
            (e) => e.message, 'message', ApiService.sessionEndedMessage)),
      );
    });
    expect(expired, 1);
  });

  test('401 on login (wrong password) is not a session expiry', () async {
    ApiService().setSession(token: 't', slug: 's');
    await withStatus(401, () async {
      await expectLater(
        ApiService().post('/auth/login', {'email': 'a', 'password': 'b'}),
        throwsA(isA<ApiException>().having(
            (e) => e.message, 'message', 'x')),
      );
    });
    expect(expired, 0);
  });

  test('other failures keep their own message and do not end the session',
      () async {
    ApiService().setSession(token: 't', slug: 's');
    for (final code in [400, 403, 404, 409, 500]) {
      await withStatus(code, () async {
        await expectLater(
          ApiService().post('/students', {}),
          throwsA(isA<ApiException>()
              .having((e) => e.statusCode, 'status', code)),
        );
      });
    }
    expect(expired, 0);
  });

  test('success passes through', () async {
    ApiService().setSession(token: 't', slug: 's');
    final r = await withStatus(200, () => ApiService().get('/me'),
        text: '{"ok":true}');
    expect(r, {'ok': true});
    expect(expired, 0);
  });

  test('401 with no token (signed out) is not a session expiry', () async {
    ApiService().clearSession();
    await withStatus(401, () async {
      await expectLater(
          ApiService().get('/students'), throwsA(isA<ApiException>()));
    });
    expect(expired, 0);
  });
}
