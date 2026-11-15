import 'package:url_launcher/url_launcher.dart';

/// The text that goes into the WhatsApp message: the notice title, then its text.
/// Only what the person already sees on the card. No link, no extra data.
String noticeShareText(Map<String, dynamic> notice) {
  final title = (notice['title'] ?? '').toString().trim();
  final content = (notice['content'] ?? '').toString().trim();
  if (title.isEmpty) return content;
  if (content.isEmpty) return title;
  return '$title\n\n$content';
}

/// Opens WhatsApp with the text filled in. The person picks the chat and taps
/// send themselves; nothing is sent from here. Returns false if it could not open.
Future<bool> shareNoticeToWhatsApp(Map<String, dynamic> notice) async {
  final uri = whatsappShareUri(noticeShareText(notice));
  try {
    return await noticeLauncher(uri);
  } catch (_) {
    return false;
  }
}

/// Opens a link outside the app. Replaced in tests only.
Future<bool> Function(Uri) noticeLauncher =
    (uri) => launchUrl(uri, mode: LaunchMode.externalApplication);

Uri whatsappShareUri(String text) =>
    Uri.https('wa.me', '/', {'text': text});
