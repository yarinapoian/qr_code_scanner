@Tags(['e2e'])
library;

import 'dart:typed_data';

import 'package:qr_scan_core/qr_scan_core.dart';
import 'package:test/test.dart';

import '../support/corners.dart';
import '../support/oracle_qr.dart';
import '../support/symbols.dart';
import '../support/synthetic_photo.dart';

SyntheticPhoto photoOf(String text) {
  return renderCode(
    matrixOf(oracleEncode(text, minVersion: 2)),
    pose: const Pose(moduleSize: 4, rotationDeg: 20),
  );
}

SyntheticPhoto fourCodes() {
  final placements = <Placement>[];
  for (var i = 0; i < 4; i++) {
    final m = matrixOf(oracleEncode('CODE-$i', minVersion: 2));
    final corners = poseCorners(
      m.width,
      Pose(rotationDeg: 30.0 * i),
      120.0 + (i % 2) * 240,
      120.0 + (i ~/ 2) * 240,
    );
    placements.add(Placement(m, corners));
  }
  return renderScene(480, 480, placements);
}

SyntheticPhoto onWideCanvas(SyntheticPhoto small, int width) {
  final w = small.image.width;
  final h = small.image.height;
  final bytes = Uint8List(width * h);
  bytes.fillRange(0, bytes.length, 255);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      bytes[y * width + x] = small.image.bytes[y * w + x];
    }
  }
  return SyntheticPhoto(LuminanceImage(width, h, bytes), small.placements);
}

void main() {
  test('tryInverted: an inverted code is read only when it is on', () {
    final photo = invertPhoto(photoOf('INVERTED'));

    final on = QrScanner().scan(photo.image);
    final off = QrScanner(options: const ScanOptions(tryInverted: false))
        .scan(photo.image);

    expect(on.codes.single.text, 'INVERTED');
    expectCornersNear(on.codes.single, photo.placements.single);
    expect(off.codes, isEmpty);
    expect(off.failure, isNotNull);
  });

  test('tryMirrored: a mirrored code is read only when it is on', () {
    final photo = mirrorPhoto(photoOf('MIRRORED'));

    final on = QrScanner().scan(photo.image);
    final off = QrScanner(options: const ScanOptions(tryMirrored: false))
        .scan(photo.image);

    expect(on.codes.single.text, 'MIRRORED');
    expect(on.codes.single.mirrored, isTrue);
    expectCornersNear(on.codes.single, photo.placements.single);
    expect(off.codes, isEmpty);
    expect(off.failure, isNotNull);
  });

  test('maxCodes: the scan stops after maxCodes codes', () {
    final photo = fourCodes();

    final all = QrScanner().scan(photo.image);
    final two = QrScanner(options: const ScanOptions(maxCodes: 2))
        .scan(photo.image);

    expect(all.codes, hasLength(4));
    expect(two.codes, hasLength(2));
  });

  test('downscaleAbove: corners are in pixels of the photo passed to scan', () {
    final photo = renderCode(
      matrixOf(oracleEncode('SCALED')),
      pose: const Pose(moduleSize: 8, rotationDeg: 10),
    );

    final r = QrScanner(options: const ScanOptions(downscaleAbove: 100))
        .scan(photo.image);

    expect(r.codes.single.text, 'SCALED');
    expectCornersNear(r.codes.single, photo.placements.single);
  });

  test(
    'D10: a 4 px-module code in a 4200 px frame is read (module ≥ 2 px)',
    () {
      final photo = onWideCanvas(
        renderCode(
          matrixOf(oracleEncode('WIDE FRAME', minVersion: 4)),
          pose: const Pose(moduleSize: 4, rotationDeg: 5),
        ),
        4200,
      );

      final r = QrScanner().scan(photo.image);

      expect(r.codes.single.text, 'WIDE FRAME');
      expectCornersNear(r.codes.single, photo.placements.single);
    },
  );
}
