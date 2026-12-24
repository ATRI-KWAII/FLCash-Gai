import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('desktop can decode all eleven Shanlan prints offline', () async {
    const scenes = [
      'jp',
      'hk',
      'sg',
      'kr',
      'au',
      'gb',
      'fr',
      'de',
      'us',
      'offline',
      'default',
    ];
    for (final scene in scenes) {
      final data = await rootBundle.load('assets/images/shanlan/$scene.webp');
      final codec = await ui.instantiateImageCodec(Uint8List.sublistView(data));
      try {
        final frame = await codec.getNextFrame();
        final image = frame.image;
        try {
          expect(image.width, 3 * image.height, reason: scene);
          expect(image.width, greaterThanOrEqualTo(1290), reason: scene);
          final pixels = (await image.toByteData())!;
          int alpha(int x, int y) =>
              pixels.getUint8(4 * (y * image.width + x) + 3);
          for (var x = 0; x < image.width; x++) {
            expect(alpha(x, 0) + alpha(x, image.height - 1), 0, reason: scene);
          }
          for (var y = 0; y < image.height; y++) {
            expect(alpha(0, y) + alpha(image.width - 1, y), 0, reason: scene);
          }
        } finally {
          image.dispose();
        }
      } finally {
        codec.dispose();
      }
    }
  });
}
