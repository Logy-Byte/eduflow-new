import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:eduflow_app/widgets/change_password_form.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a fresh token from a password change is stored', () async {
    SharedPreferences.setMockInitialValues({'eduflow_token': 'old'});
    await keepSessionAfterPasswordChange({'status': 'success', 'access_token': 'new-token'});
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('eduflow_token'), 'new-token');
  });

  test('a reply without a token leaves the stored token alone', () async {
    SharedPreferences.setMockInitialValues({'eduflow_token': 'old'});
    await keepSessionAfterPasswordChange({'status': 'success'});
    await keepSessionAfterPasswordChange(null);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('eduflow_token'), 'old');
  });
}
