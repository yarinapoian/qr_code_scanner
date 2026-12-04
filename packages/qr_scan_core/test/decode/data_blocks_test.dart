@Tags(['unit'])
library;

import 'dart:typed_data';

import 'package:qr_scan_core/src/common/ec_level.dart';
import 'package:qr_scan_core/src/common/version.dart';
import 'package:qr_scan_core/src/decode/data_blocks.dart';
import 'package:test/test.dart';

import '../support/symbols.dart';

void main() {
  for (final shape in [
    (5, EcLevel.Q),
    (1, EcLevel.L),
    (40, EcLevel.H),
    (13, EcLevel.M),
  ]) {
    final v = Version.byNumber(shape.$1);
    final level = shape.$2;

    test(
      'ISO 18004 §7.6: v${v.number}-${level.name} de-interleaves short and long blocks',
      () {
        final ec = v.ecBlocksFor(level);
        final raw = Uint8List(v.totalCodewords);
        var b = 0;
        for (final g in ec.groups) {
          for (var k = 0; k < g.count; k++, b++) {
            final len = g.dataCodewords + ec.ecCodewordsPerBlock;
            for (var i = 0; i < len; i++) {
              raw[interleavedIndex(v, level, b, i)] = (b * 31 + i) & 0xFF;
            }
          }
        }

        final blocks = DataBlocks.deinterleave(raw, v, level);

        expect(blocks, hasLength(ec.blockCount));
        for (var k = 0; k < blocks.length; k++) {
          for (var i = 0; i < blocks[k].codewords.length; i++) {
            expect(
              blocks[k].codewords[i],
              (k * 31 + i) & 0xFF,
              reason: 'block $k, codeword $i',
            );
          }
        }
      },
    );
  }
}
