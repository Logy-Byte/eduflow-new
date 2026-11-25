import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:eduflow_app/core/constants.dart';

void main() {
  test('Android debug builds default to the deployed API', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);

    expect(AppConstants.apiBaseUrl, AppConstants.productionApiUrl);
  });
}
