@Tags(['unit'])
library;

import 'package:qr_scan_core/src/common/bit_matrix.dart';
import 'package:qr_scan_core/src/common/module_geometry.dart';
import 'package:qr_scan_core/src/common/version.dart';
import 'package:test/test.dart';

import '../support/oracle_qr.dart';
import '../support/symbols.dart';

bool isAlignmentPattern(BitMatrix m, int cx, int cy) {
  for (var dy = -2; dy <= 2; dy++) {
    for (var dx = -2; dx <= 2; dx++) {
      final ring = dx.abs() > dy.abs() ? dx.abs() : dy.abs();
      final shouldBeDark = ring != 1;
      if (m.get(cx + dx, cy + dy) != shouldBeDark) return false;
    }
  }
  return true;
}

void main() {
  for (var number = 2; number <= 40; number++) {
    test(
      'ISO 18004 Annex E: v$number alignment centres match a qr-package symbol',
      () {
        final v = Version.byNumber(number);
        final m = matrixOf(oracleEncode('A', minVersion: number));
        final c = v.alignmentCenters;

        expect(m.width, v.size);
        for (var i = 0; i < c.length; i++) {
          for (var j = 0; j < c.length; j++) {
            final overlaps = ModuleGeometry.alignmentOverlapsFinder(
              i,
              j,
              c.length,
            );
            if (overlaps) continue;
            expect(
              isAlignmentPattern(m, c[j], c[i]),
              isTrue,
              reason: '(${c[j]}, ${c[i]})',
            );
          }
        }
      },
    );
  }

  test('guard: version 41 does not exist', () {
    expect(() => Version.byNumber(41), throwsRangeError);
    expect(Version.forSize(22), isNull);
  });
}
