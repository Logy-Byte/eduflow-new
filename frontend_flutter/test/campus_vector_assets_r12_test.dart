import 'dart:ui' as ui;
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:vector_graphics/vector_graphics.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final phase in ['morning', 'afternoon', 'evening', 'night']) {
    for (final dark in [false, true]) {
      test('compiled source vector renders $phase dark=$dark', () async {
        final asset =
            'assets/illustrations/campus/$phase${dark ? '-dark' : ''}.svg.vec';
        final compiled = await rootBundle.load(asset);
        expect(compiled.lengthInBytes, lessThan(180 * 1024));
        final picture = await vg.loadPicture(AssetBytesLoader(asset), null);
        expect(picture.size, const ui.Size(1000, 493));
        final recorder = ui.PictureRecorder();
        final canvas = ui.Canvas(recorder)..scale(.4);
        canvas.drawPicture(picture.picture);
        final resized = recorder.endRecording();
        final image = await resized.toImage(400, 197);
        final bytes =
            (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
        final colors = <int>{};
        var solid = 0;
        for (var i = 0; i < bytes.lengthInBytes; i += 4) {
          if (bytes.getUint8(i + 3) > 30) {
            solid++;
            colors.add(bytes.getUint32(i));
          }
        }
        expect(solid, greaterThan(400 * 197 * .35));
        expect(colors.length, greaterThan(200));
        image.dispose();
        resized.dispose();
        picture.picture.dispose();
      });
    }
  }
}
