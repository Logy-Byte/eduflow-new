import 'dart:io';

Future<String> openHtmlForPrintImpl(String filename, String htmlText) async {
  final file = File('${Directory.systemTemp.path}/$filename');
  await file.writeAsString(htmlText);
  return file.path;
}
