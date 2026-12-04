library;

import 'package:qr_scan_core/qr_scan_core.dart';
import 'package:test/test.dart';

import 'synthetic_photo.dart';

double moduleSizeOf(Placement p) {
  final c = p.corners;
  final sides =
      c.topLeft.distanceTo(c.topRight) +
      c.topRight.distanceTo(c.bottomRight) +
      c.bottomRight.distanceTo(c.bottomLeft) +
      c.bottomLeft.distanceTo(c.topLeft);
  return sides / 4 / p.symbol.width;
}

void expectCornersNear(QrCode code, Placement p) {
  final tolerance = moduleSizeOf(p) / 2;
  final got = code.corners!.points;
  final want = p.corners.points;
  for (var i = 0; i < 4; i++) {
    expect(
      got[i].distanceTo(want[i]),
      lessThanOrEqualTo(tolerance),
      reason: 'corner $i of "${code.text}": got ${got[i]}, want ${want[i]}',
    );
  }
}
