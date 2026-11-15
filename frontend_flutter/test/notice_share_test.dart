import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/widgets/notice_share.dart';

void main() {
  test('share text is the title then the content, nothing else', () {
    expect(noticeShareText({'title': 'Holiday', 'content': 'School is closed.', 'target_audience': 'all', 'priority': 'urgent'}),
        'Holiday\n\nSchool is closed.');
    expect(noticeShareText({'title': 'Only title'}), 'Only title');
    expect(noticeShareText({'content': 'Only body'}), 'Only body');
  });

  test('the link is wa.me with the text encoded and no phone number', () {
    final u = whatsappShareUri('Holiday\n\nA & B 100%');
    expect(u.scheme, 'https');
    expect(u.host, 'wa.me');
    expect(u.queryParameters['text'], 'Holiday\n\nA & B 100%');
    expect(u.path, '/');
  });
}
