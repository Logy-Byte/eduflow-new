import 'dart:io';

Future<String> saveTextFileImpl(String filename, String contents) async {
  final file = File('${Directory.systemTemp.path}/$filename');
  await file.writeAsString(contents);
  return file.path;
}
