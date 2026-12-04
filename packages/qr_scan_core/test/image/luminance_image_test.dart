@Tags(['unit'])
library;

import 'dart:typed_data';

import 'package:qr_scan_core/qr_scan_core.dart';
import 'package:test/test.dart';

void main() {
  test(
    'fromYPlane with a padded row stride copies only the visible pixels',
    () {
      final plane = Uint8List.fromList([1, 2, 3, 99, 4, 5, 6, 99]);

      final image = LuminanceImage.fromYPlane(3, 2, plane, rowStride: 4);

      expect(image.bytes, [1, 2, 3, 4, 5, 6]);
    },
  );

  test('fromYPlane without padding keeps the caller buffer (design doc)', () {
    final plane = Uint8List.fromList([1, 2, 3, 4, 5, 6]);

    final image = LuminanceImage.fromYPlane(3, 2, plane);
    plane[0] = 200;

    expect(image.get(0, 0), 200);
  });

  test('guard: a downscale factor below 1', () {
    expect(
      () => LuminanceImage(2, 2, Uint8List(4)).downscaled(0),
      throwsArgumentError,
    );
  });

  test('the main constructor keeps the caller buffer (design doc)', () {
    final bytes = Uint8List.fromList([1, 2, 3, 4]);

    final image = LuminanceImage(2, 2, bytes);
    bytes[3] = 9;

    expect(image.get(1, 1), 9);
  });

  test('fromRgba and a padded fromYPlane copy the caller buffer', () {
    final rgba = Uint8List.fromList([10, 10, 10, 255]);
    final plane = Uint8List.fromList([1, 99, 2, 99]);

    final fromRgba = LuminanceImage.fromRgba(1, 1, rgba);
    final padded = LuminanceImage.fromYPlane(1, 2, plane, rowStride: 2);
    rgba[0] = 200;
    plane[0] = 200;

    expect(fromRgba.get(0, 0), 10);
    expect(padded.get(0, 0), 1);
  });

  test(
    'ITU-R BT.601 luma weights and a white background under transparency',
    () {
      final rgba = Uint8List.fromList([
        255,
        0,
        0,
        255,
        0,
        255,
        0,
        255,
        0,
        0,
        255,
        255,
        0,
        0,
        0,
        0,
      ]);

      final image = LuminanceImage.fromRgba(4, 1, rgba);

      expect(image.bytes, [76, 150, 29, 255]);
    },
  );

  test('guards: one negative side, short padded plane, longer dense plane', () {
    expect(() => LuminanceImage(-1, 0, Uint8List(0)), throwsArgumentError);
    expect(() => LuminanceImage(0, -1, Uint8List(0)), throwsArgumentError);
    expect(
      () => LuminanceImage.fromRgba(-1, 0, Uint8List(0)),
      throwsArgumentError,
    );
    expect(
      () => LuminanceImage.fromRgba(0, -1, Uint8List(0)),
      throwsArgumentError,
    );
    expect(
      () => LuminanceImage.fromYPlane(4, 3, Uint8List(11)),
      throwsArgumentError,
    );
  });

  test(
    'fromYPlane with a plane longer than width × height copies the rows',
    () {
      final plane = Uint8List.fromList([1, 2, 3, 4, 5]);

      final image = LuminanceImage.fromYPlane(2, 2, plane);

      expect(image.bytes, [1, 2, 3, 4]);
    },
  );

  test('constructors keep width and height of non-square images', () {
    final dense = LuminanceImage.fromYPlane(3, 1, Uint8List(3));
    final padded = LuminanceImage.fromYPlane(3, 1, Uint8List(4), rowStride: 4);
    final rgba = LuminanceImage.fromRgba(3, 1, Uint8List(12));

    for (final image in [dense, padded, rgba]) {
      expect(image.width, 3);
      expect(image.height, 1);
    }
  });

  test('get rejects every side outside the image', () {
    final image = LuminanceImage(3, 2, Uint8List(6));

    expect(() => image.get(-1, 0), throwsRangeError);
    expect(() => image.get(0, -1), throwsRangeError);
    expect(() => image.get(3, 0), throwsRangeError);
    expect(() => image.get(0, 2), throwsRangeError);
    expect(image.get(2, 1), 0);
  });

  test('inverted maps v to 255 − v', () {
    final image = LuminanceImage(3, 1, Uint8List.fromList([0, 100, 255]));

    expect(image.inverted().bytes, [255, 155, 0]);
  });

  test('downscaled averages each block with rounding to nearest', () {
    final image = LuminanceImage(
      4,
      2,
      Uint8List.fromList([1, 2, 10, 10, 3, 4, 10, 11]),
    );

    final small = image.downscaled(2);

    expect(small.width, 2);
    expect(small.height, 1);
    expect(small.bytes, [3, 10]);
  });
}
