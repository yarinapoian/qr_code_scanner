@Tags(['e2e'])
library;

import 'dart:typed_data';

import 'package:qr_scan_core/qr_scan_core.dart';
import 'package:test/test.dart';

import '../support/oracle_qr.dart';
import '../support/symbols.dart';
import '../support/synthetic_photo.dart';

Placement labelOnSheet(Homography sheet, int side, int i, int n, int gap) {
  Point at(int x, int y) => sheet.apply(x / side, y / side);

  final x0 = (i % 2) * (n + gap);
  final y0 = (i ~/ 2) * (n + gap);
  final symbol = matrixOf(oracleEncode('LABEL-$i', minVersion: 6));
  final corners = Quad(
    at(x0, y0),
    at(x0 + n, y0),
    at(x0 + n, y0 + n),
    at(x0, y0 + n),
  );
  return Placement(symbol, corners);
}

ScanReport scanTiltedSheet() {
  const n = 41;
  const gap = 4;
  const side = 2 * n + gap;
  const pose = Pose(moduleSize: 4, tiltXDeg: 25, tiltYDeg: 10, rotationDeg: 15);
  final sheet = Homography.unitSquareTo(
    poseCorners(side, pose, 296, 296).points,
  );

  final placements = <Placement>[];
  for (var i = 0; i < 4; i++) {
    placements.add(labelOnSheet(sheet, side, i, n, gap));
  }
  return QrScanner().scan(renderScene(592, 592, placements).image);
}

Set<String> texts(ScanReport r) {
  final out = <String>{};
  for (final c in r.codes) {
    out.add(c.text);
  }
  return out;
}

void main() {
  test('B1/H1: four labels on one tilted sheet are all read', () {
    final r = scanTiltedSheet();

    expect(texts(r), {'LABEL-0', 'LABEL-1', 'LABEL-2', 'LABEL-3'});
    expect(r.failure, isNull);
  });

  test('B1/H2: four labels on a regular grid of finders are all read', () {
    final placements = <Placement>[];
    for (var i = 0; i < 4; i++) {
      final symbol = matrixOf(oracleEncode('GRID-$i', minVersion: 5));
      final corners = poseCorners(
        37,
        const Pose(moduleSize: 4),
        120.0 + (i % 2) * 240,
        120.0 + (i ~/ 2) * 240,
      );
      placements.add(Placement(symbol, corners));
    }

    final r = QrScanner().scan(renderScene(480, 480, placements).image);

    expect(texts(r), {'GRID-0', 'GRID-1', 'GRID-2', 'GRID-3'});
  });

  test('B1: a normal and an inverted code in one photo are both read', () {
    final normal = renderCode(matrixOf(oracleEncode('NORMAL')));
    final inverted = invertPhoto(renderCode(matrixOf(oracleEncode('INVERS'))));
    final w = normal.image.width;
    final h = normal.image.height;
    final bytes = Uint8List(2 * w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        bytes[y * 2 * w + x] = normal.image.bytes[y * w + x];
        bytes[y * 2 * w + w + x] = inverted.image.bytes[y * w + x];
      }
    }

    final r = QrScanner().scan(LuminanceImage(2 * w, h, bytes));

    expect(texts(r), {'NORMAL', 'INVERS'});
  });
}
