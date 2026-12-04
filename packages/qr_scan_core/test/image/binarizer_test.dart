@Tags(['unit'])
library;

import 'dart:typed_data';

import 'package:qr_scan_core/qr_scan_core.dart';
import 'package:qr_scan_core/src/image/binarizer.dart';
import 'package:test/test.dart';

import '../support/oracle_qr.dart';
import '../support/symbols.dart';
import '../support/synthetic_photo.dart';

void main() {
  test(
    '50 % shadow over half the code: local 8×8 ≈ exact, global Otsu fails',
    () {
      final p = renderCode(
        matrixOf(oracleEncode('SHADOW', minVersion: 4)),
        pose: const Pose(moduleSize: 4),
        options: const PhotoOptions(shadow: 0.5),
      );
      final local = binarizationErrorRate(
        p,
        const LocalBlockBinarizer().binarize(p.image),
      );
      final global = binarizationErrorRate(
        p,
        const OtsuBinarizer().binarize(p.image),
      );
      expect(local, lessThan(0.01));
      expect(global, greaterThan(0.1));
    },
  );

  test('a flat light image binarizes to no dark pixel (flat-block rule)', () {
    final flat = Uint8List(64 * 64);
    flat.fillRange(0, flat.length, 230);

    final binary = const LocalBlockBinarizer().binarize(
      LuminanceImage(64, 64, flat),
    );

    expect(binary.popCount, 0);
  });

  test('a large flat area next to a code stays light', () {
    final p = renderCode(matrixOf(oracleEncode('FLAT', minVersion: 2)));
    final w = p.image.width;
    final h = p.image.height;
    final wide = Uint8List(3 * w * h);
    wide.fillRange(0, wide.length, 200);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        wide[y * 3 * w + x] = p.image.bytes[y * w + x];
      }
    }

    final binary = const LocalBlockBinarizer().binarize(
      LuminanceImage(3 * w, h, wide),
    );

    var darkInFlatArea = 0;
    for (var y = 0; y < h; y++) {
      for (var x = 2 * w; x < 3 * w; x++) {
        if (binary.get(x, y)) darkInFlatArea++;
      }
    }
    expect(darkInFlatArea, 0);
  });
}
