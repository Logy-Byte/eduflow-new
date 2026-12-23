import 'save_text_file_stub.dart'
    if (dart.library.html) 'save_text_file_web.dart'
    if (dart.library.io) 'save_text_file_io.dart';

/// Hands a generated file to the person using the app.
///
/// On the web this is a real download the browser saves. Everywhere else it is written
/// to a temporary file and the path is returned, because a phone has no download shelf
/// to put it on.
Future<String> saveTextFile(String filename, String contents) =>
    saveTextFileImpl(filename, contents);
