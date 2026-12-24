import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:eduflow_app/screens/notices_screen.dart';
import 'package:eduflow_app/state/auth_provider.dart';
import 'package:eduflow_app/widgets/notice_share.dart';

void main() {
  test('share text is the title then the content, nothing else', () {
    expect(
        noticeShareText({
          'title': 'Holiday',
          'content': 'School is closed.',
          'target_audience': 'all',
          'priority': 'urgent'
        }),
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

  test('a launcher that returns false or throws gives false, not a crash',
      () async {
    final old = noticeLauncher;
    addTearDown(() => noticeLauncher = old);
    noticeLauncher = (_) async => false;
    expect(await shareNoticeToWhatsApp({'title': 'A'}), false);
    noticeLauncher = (_) async => throw Exception('no handler');
    expect(await shareNoticeToWhatsApp({'title': 'A'}), false);
    Uri? seen;
    noticeLauncher = (u) async {
      seen = u;
      return true;
    };
    expect(
        await shareNoticeToWhatsApp(
            {'title': 'Holiday', 'content': 'Closed & shut'}),
        true);
    expect(seen!.queryParameters['text'], 'Holiday\n\nClosed & shut');
  });

  testWidgets(
      'tapping share on a card: launches once, shows the snackbar when it fails',
      (tester) async {
    final old = noticeLauncher;
    addTearDown(() => noticeLauncher = old);
    var calls = 0;
    noticeLauncher = (_) async {
      calls++;
      return false;
    };
    await tester.binding.setSurfaceSize(const Size(900, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await http.runWithClient(() async {
      await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
        create: (_) => AuthProvider(),
        child: const MaterialApp(home: NoticesScreen()),
      ));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byTooltip('Notice actions'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share to WhatsApp'));
      await tester.pump(const Duration(milliseconds: 300));
    },
        () => MockClient((r) async => http.Response(
            '[{"id":1,"title":"Holiday","content":"School is closed.","priority":"normal","target_audience":"all","created_at":"2026-11-15T10:00:00"}]',
            200,
            headers: {'content-type': 'application/json'})));
    expect(calls, 1);
    expect(find.text('Could not open WhatsApp.'), findsOneWidget);
  });
}
