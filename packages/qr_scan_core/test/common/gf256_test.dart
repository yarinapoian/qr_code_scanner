@Tags(['unit'])
library;

import 'package:qr_scan_core/src/common/gf256.dart';
import 'package:test/test.dart';

int peasantMul(int a, int b) {
  var r = 0;
  while (b > 0) {
    if (b & 1 != 0) r ^= a;
    a <<= 1;
    if (a & 0x100 != 0) a ^= 0x11D;
    b >>= 1;
  }
  return r;
}

void main() {
  test('ISO 18004 §7.5.2: GF(256) mul, add and div over all 256×256 pairs', () {
    for (var a = 0; a < 256; a++) {
      for (var b = 0; b < 256; b++) {
        expect(Gf256.mul(a, b), peasantMul(a, b), reason: '$a*$b');
        expect(Gf256.add(a, b), a ^ b);
        if (b != 0) expect(Gf256.mul(Gf256.div(a, b), b), a, reason: '$a/$b');
      }
    }
  });

  test('guards: elements outside 0..255 and division by zero', () {
    expect(() => Gf256.mul(256, 1), throwsRangeError);
    expect(() => Gf256.mul(1, -1), throwsRangeError);
    expect(() => Gf256.div(1, 0), throwsArgumentError);
  });
}
