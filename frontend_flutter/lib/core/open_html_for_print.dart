import 'open_html_for_print_stub.dart'
    if (dart.library.html) 'open_html_for_print_web.dart'
    if (dart.library.io) 'open_html_for_print_io.dart';

/// Hands a print-ready HTML document to the person using the app.
///
/// On the web the document opens in a new tab where the browser's own print
/// dialog does the rest. Elsewhere it is written to a temporary file and the
/// path is returned, because a phone has no print dialog to open.
Future<String> openHtmlForPrint(String filename, String html) =>
    openHtmlForPrintImpl(filename, html);
