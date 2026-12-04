@Tags(['unit'])
library;

import 'package:qr_scan_core/src/common/bit_matrix.dart';
import 'package:qr_scan_core/src/decode/version_info.dart';
import 'package:test/test.dart';

import '../support/oracle_qr.dart';
import '../support/symbols.dart';

int bottomLeftCopy(BitMatrix m) {
  final n = m.width;
  var word = 0;
  for (var i = 17; i >= 0; i--) {
    final bit = m.get(i ~/ 3, n - 11 + i % 3);
    word = (word << 1) | (bit ? 1 : 0);
  }
  return word;
}

List<int> damagedUpTo3Bits(int word) {
  final out = <int>[word];
  for (var a = 0; a < 18; a++) {
    out.add(word ^ (1 << a));
    for (var b = a + 1; b < 18; b++) {
      out.add(word ^ (1 << a) ^ (1 << b));
      for (var c = b + 1; c < 18; c++) {
        out.add(word ^ (1 << a) ^ (1 << b) ^ (1 << c));
      }
    }
  }
  return out;
}

void main() {
  test('ISO 18004 Annex D: version 7 information word is 0x07C94', () {
    final m = matrixOf(oracleEncode('V7', minVersion: 7));

    expect(bottomLeftCopy(m), 0x07C94);
    expect(VersionInfoCodec.read(m), [0x07C94, 0x07C94]);
  });

  test('ISO 18004 §7.10: both copies read as the qr-package word, ≤3 bit errors corrected, v7–40', () {
    for (var v = 7; v <= 40; v++) {
      final m = matrixOf(oracleEncode('V$v', minVersion: v));
      final reference = bottomLeftCopy(m);

      expect(VersionInfoCodec.read(m), [reference, reference], reason: 'v$v');
      final readsAsV = isA<VersionInfoRead>().having(
        (r) => r.version,
        'version',
        v,
      );
      for (final word in damagedUpTo3Bits(reference)) {
        expect(VersionInfoCodec.decode([word, 0]), readsAsV);
        expect(VersionInfoCodec.decode([0, word]), readsAsV);
      }
    }
  });

  test(
    'ISO 18004 §7.10: a word 4+ bits from every valid word is unreadable',
    () {
      final m = matrixOf(oracleEncode('V9', minVersion: 9));
      final reference = bottomLeftCopy(m);
      final damaged = reference ^ 0x0F;

      final reading = VersionInfoCodec.decode([damaged, damaged]);

      expect(reading, isA<VersionInfoUnreadable>());
    },
  );

  test('guard: version 6 has no version information', () {
    expect(() => VersionInfoCodec.encode(6), throwsRangeError);
  });
}
