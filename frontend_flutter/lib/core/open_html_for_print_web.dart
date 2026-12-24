// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;

Future<String> openHtmlForPrintImpl(String filename, String htmlText) async {
  final blob = html.Blob([htmlText], 'text/html');
  final url = html.Url.createObjectUrlFromBlob(blob);
  // A new tab, because the browser prints the tab, not a dialog we control.
  html.window.open(url, '_blank');
  // The tab holds its own copy of the document, so the URL can be released.
  html.Url.revokeObjectUrl(url);
  return filename;
}
