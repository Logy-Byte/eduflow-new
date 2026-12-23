import 'dart:io';

Future<String> saveBytesFileImpl(
    String filename, List<int> bytes, String mimeType) async {
  final file = File('${Directory.systemTemp.path}/$filename');
  await file.writeAsBytes(bytes);
  return file.path;
}
