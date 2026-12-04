@Tags(['e2e'])
library;

import 'package:qr_scan_core/qr_scan_core.dart';
import 'package:test/test.dart';

import '../support/bit_writer.dart';
import '../support/symbol_builder.dart';
import '../support/synthetic_photo.dart';

class DataCase {
  const DataCase(this.name, this.write, this.expected);

  final String name;

  final void Function(BitWriter w) write;

  final Object expected;
}

BitMatrix symbolOf(void Function(BitWriter w) write) {
  final w = BitWriter();
  write(w);
  return v1LowSymbolWithData(w.toBytes(capacity: v1LowDataCodewords));
}

void eciUtf8TwoBytes(BitWriter w) {
  w.write(0x7, 4);
  w.write(0x80, 8);
  w.write(26, 8);
  w.write(0x4, 4);
  w.write(2, 8);
  w.write(0xC3, 8);
  w.write(0xA9, 8);
  w.write(0, 4);
}

void eciLatin1ThreeBytes(BitWriter w) {
  w.write(0x7, 4);
  w.write(0xC0, 8);
  w.write(3, 16);
  w.write(0x4, 4);
  w.write(2, 8);
  w.write(0xC3, 8);
  w.write(0xA9, 8);
  w.write(0, 4);
}

void eciShiftJisTwoBytes(BitWriter w) {
  w.write(0x7, 4);
  w.write(0x80, 8);
  w.write(20, 8);
  w.write(0, 4);
}

void byteCountPastTheEnd(BitWriter w) {
  w.write(0x4, 4);
  w.write(30, 8);
  w.write(0x41, 8);
}

void nonZeroPadding(BitWriter w) {
  w.write(0x1, 4);
  w.write(1, 10);
  w.write(7, 4);
  w.write(0, 4);
  w.write(3, 2);
}

void alphanumericValue45(BitWriter w) {
  w.write(0x2, 4);
  w.write(1, 9);
  w.write(45, 6);
  w.write(0, 4);
}

void invalidUtf8UnderEci26(BitWriter w) {
  w.write(0x7, 4);
  w.write(26, 8);
  w.write(0x4, 4);
  w.write(1, 8);
  w.write(0xFF, 8);
  w.write(0, 4);
}

void fnc1First(BitWriter w) {
  w.write(0x5, 4);
  w.write(0x1, 4);
  w.write(1, 10);
  w.write(7, 4);
}

const cases = [
  DataCase(
    'ISO 18004 §7.4.2: ECI 26 in the 2-byte designator form',
    eciUtf8TwoBytes,
    'é',
  ),
  DataCase(
    'ISO 18004 §7.4.2: ECI 3 in the 3-byte designator form',
    eciLatin1ThreeBytes,
    'Ã©',
  ),
  DataCase(
    'ISO 18004 §7.4.2: ECI 20 (2-byte form) is outside the MVP',
    eciShiftJisTwoBytes,
    UnsupportedMode('ECI 20'),
  ),
  DataCase(
    'byte count longer than the data',
    byteCountPastTheEnd,
    MalformedData('bad byte segment'),
  ),
  DataCase(
    'ISO 18004 §7.4.9: non-zero bits after the terminator',
    nonZeroPadding,
    MalformedData('non-zero bits after terminator'),
  ),
  DataCase(
    'ISO 18004 §7.4.4: alphanumeric value 45',
    alphanumericValue45,
    MalformedData('bad alphanumeric segment'),
  ),
  DataCase(
    'byte segment under ECI 26 that is not UTF-8',
    invalidUtf8UnderEci26,
    MalformedData('byte segment is not valid UTF-8'),
  ),
  DataCase(
    'ISO 18004 §7.4.8: FNC1 is outside the MVP',
    fnc1First,
    UnsupportedMode('FNC1'),
  ),
];

void main() {
  test('the test symbol builder writes a symbol that decodes to its data', () {
    final m = symbolOf((w) {
      w.write(0x1, 4);
      w.write(3, 10);
      w.write(123, 10);
      w.write(0, 4);
    });

    expect(
      QrMatrixDecoder.decode(m),
      isA<DecodeSuccess>().having((r) => r.code.text, 'text', '123'),
    );
  });

  for (final c in cases) {
    test('decoder: ${c.name}', () {
      final r = QrMatrixDecoder.decode(symbolOf(c.write));

      final expected = c.expected;
      if (expected is String) {
        expect(
          r,
          isA<DecodeSuccess>().having((r) => r.code.text, 'text', expected),
        );
      } else {
        expect(
          r,
          isA<DecodeFailure>().having((r) => r.failure, 'failure', expected),
        );
      }
    });

    test('scanner: ${c.name}', () {
      final r = QrScanner().scan(renderCode(symbolOf(c.write)).image);

      final expected = c.expected;
      if (expected is String) {
        expect(r.codes.single.text, expected);
      } else {
        expect(r.codes, isEmpty);
        expect(r.failure, expected);
      }
    });
  }
}
