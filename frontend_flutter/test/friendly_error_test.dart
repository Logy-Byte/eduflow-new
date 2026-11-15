import 'package:flutter_test/flutter_test.dart';

import 'package:eduflow_app/core/api_service.dart';
import 'package:eduflow_app/core/friendly_error.dart';

void main() {
  test('server message is shown as sent', () {
    expect(friendlyError(ApiException('Email already exists', 400)),
        'Email already exists');
  });

  test('other errors give a plain sentence with no address or class name', () {
    final t = friendlyError(Exception(
        'ClientException: Failed to fetch, uri=https://example.test/api/x'));
    expect(t.contains('uri'), isFalse);
    expect(t.contains('Exception'), isFalse);
    expect(t.contains('http'), isFalse);
    expect(t, isNotEmpty);
  });
}
