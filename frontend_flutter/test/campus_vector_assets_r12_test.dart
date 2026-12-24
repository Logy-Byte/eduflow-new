// The live campus uses two transparent compressed layers and a separately
// painted motion overlay; validate the actual shipped assets, not retired SVGs.
import 'dart:ui' as ui;
import 'package:eduflow_app/widgets/dashboard_reference_scene.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final (phase, hour) in [
    ('morning', 8),
    ('afternoon', 13),
    ('evening', 18),
    ('night', 22)
  ]) {
    for (final dark in [false, true]) {
      for (final mobile in [false, true]) {
        test(
            'compressed transparent campus layers $phase dark=$dark mobile=$mobile',
            () async {
          final providers = DashboardReferenceScene.providersFor(
              DateTime(2026, 12, 24, hour), dark,
              mobile: mobile);
          expect(providers.length, 2);
          final layers = <ui.Image>[];
          var compressed = 0;
          for (final provider in providers) {
            expect(
                provider.assetName, contains(mobile ? '/mobile/' : '/layers/'));
            final data = await rootBundle.load(provider.assetName);
            compressed += data.lengthInBytes;
            final codec = await ui.instantiateImageCodec(data.buffer
                .asUint8List(data.offsetInBytes, data.lengthInBytes));
            final frame = await codec.getNextFrame();
            expect(frame.image.width, mobile ? 679 : 900);
            expect(frame.image.height, mobile ? 335 : 444);
            layers.add(frame.image);
            codec.dispose();
          }
          expect(compressed, lessThan(40 * 1024));
          final recorder = ui.PictureRecorder();
          final canvas = ui.Canvas(recorder);
          for (final image in layers) {
            canvas.drawImageRect(
                image,
                ui.Rect.fromLTWH(
                    0, 0, image.width.toDouble(), image.height.toDouble()),
                const ui.Rect.fromLTWH(0, 0, 400, 197),
                ui.Paint());
          }
          final picture = recorder.endRecording();
          final raster = await picture.toImage(400, 197);
          final bytes =
              (await raster.toByteData(format: ui.ImageByteFormat.rawRgba))!;
          final colors = <int>{};
          var solid = 0;
          for (var i = 0; i < bytes.lengthInBytes; i += 4) {
            if (bytes.getUint8(i + 3) > 30) {
              solid++;
              colors.add(bytes.getUint32(i));
            }
          }
          // Original amount of visible geometry and substantial color variation
          // persist; sky remains transparent for live atmospheric movement.
          expect(solid, greaterThan(400 * 197 * .35));
          expect(solid, lessThan(400 * 197 * .9));
          expect(colors.length, greaterThan(200));
          raster.dispose();
          picture.dispose();
          for (final image in layers) image.dispose();
        });
      }
    }
  }
}
