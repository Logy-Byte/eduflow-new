import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:eduflow_app/widgets/eduflow_canvas_glyphs.dart';

void main() {
  testWidgets(
      'every 239 approved glyphs paint synchronous visible transparent vectors',
      (t) async {
    final names = Directory('tool/icons/source')
        .listSync()
        .whereType<File>()
        .where((f) => f.path.endsWith('.svg'))
        .map((f) => f.uri.pathSegments.last.replaceAll('.svg', ''))
        .toList();
    expect(names.length, 239);
    await t.runAsync(() async {
      for (final name in names) {
        final recorder = ui.PictureRecorder();
        EduFlowCanvasGlyphPainter(name, Colors.black)
            .paint(Canvas(recorder), const Size(48, 48));
        final picture = recorder.endRecording();
        final image = await picture.toImage(48, 48);
        final bytes =
            await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        final pixels = bytes!.buffer.asUint8List();
        int visible = 0;
        for (var i = 3; i < pixels.length; i += 4) {
          if (pixels[i] > 0) visible++;
        }
        expect(visible, greaterThan(12),
            reason: '$name has actual stroke pixels');
        expect(visible, lessThan(48 * 48 * .68),
            reason: '$name does not fill a background tile');
        for (final n in [0, 47, 47 * 48, 48 * 48 - 1]) {
          expect(pixels[n * 4 + 3], 0, reason: '$name has transparent corners');
        }
        image.dispose();
        picture.dispose();
      }
    });
  });
}
