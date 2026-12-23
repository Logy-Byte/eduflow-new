import 'save_bytes_file_stub.dart'
    if (dart.library.html) 'save_bytes_file_web.dart'
    if (dart.library.io) 'save_bytes_file_io.dart';

/// Hands a generated binary file, such as a PDF, to the person using the app.
///
/// On the web this is a real download the browser saves. Everywhere else it is
/// written to a temporary file and the path is returned.
Future<String> saveBytesFile(String filename, List<int> bytes, String mimeType) =>
    saveBytesFileImpl(filename, bytes, mimeType);
