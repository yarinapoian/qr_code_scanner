@Tags(['property'])
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:kiri_check/kiri_check.dart';
import 'package:qr/qr.dart' show QrEciValue, QrPayload;
import 'package:qr_scan_core/qr_scan_core.dart';
import 'package:test/test.dart';

import '../support/oracle_qr.dart';
import '../support/symbols.dart';

const seed = 20261205;

const alphanumericChars = r'0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ $%*+-./:';

const utf8Pieces = ['é', 'Ж', 'abc', '€', '👋', 'ß'];

class Segments {
  Segments(this.payload, this.text);

  final QrPayload payload;

  final String text;
}

Segments build(bool startUtf8, List<int> plan) {
  final payload = QrPayload();
  final text = StringBuffer();
  var utf8Now = startUtf8;
  payload.addECI(utf8Now ? QrEciValue.utf8 : QrEciValue.iso8859_1);

  for (final step in plan) {
    final content = step >> 2;
    switch (step % 4) {
      case 0:
        final digits = '${content % 100000}';
        payload.addNumeric(digits);
        text.write(digits);
      case 1:
        final s =
            alphanumericChars[content % 45] +
            alphanumericChars[(content ~/ 45) % 45];
        payload.addAlphaNumeric(s);
        text.write(s);
      case 2:
        final bytes = byteSegment(content, utf8Now);
        payload.addTypedData(Uint8List.fromList(bytes));
        if (utf8Now) {
          text.write(utf8.decode(bytes));
        } else {
          text.write(latin1.decode(bytes));
        }
      default:
        utf8Now = !utf8Now;
        payload.addECI(utf8Now ? QrEciValue.utf8 : QrEciValue.iso8859_1);
    }
  }
  return Segments(payload, text.toString());
}

List<int> byteSegment(int content, bool utf8Now) {
  if (utf8Now) {
    final piece = utf8Pieces[content % utf8Pieces.length];
    return utf8.encode('$piece${content % 7}');
  }
  return [0xC3, 0xA9, 0x41 + content % 26, 0xE9];
}

void main() {
  property('PP2: segment sequences with ECI 3 / ECI 26 switches decode to the concatenation', () {
    forAll(
      combine2(
        boolean(),
        list(integer(min: 0, max: 1 << 20), minLength: 1, maxLength: 7),
      ),
      (t) {
        final (startUtf8, plan) = t;
        final segments = build(startUtf8, plan);

        final s = oracleEncodePayload(segments.payload, ec: OracleEc.l);
        final r = QrMatrixDecoder.decode(matrixOf(s));

        expect(
          r,
          isA<DecodeSuccess>().having(
            (r) => r.code.text,
            'text',
            segments.text,
          ),
        );
      },
      seed: seed,
      maxExamples: 300,
    );
  });

  test(
    'PP2 regression: two byte segments after one ECI 3 both stay ISO-8859-1',
    () {
      final segments = build(false, [2, 2]);

      final r = QrMatrixDecoder.decode(
        matrixOf(oracleEncodePayload(segments.payload)),
      );

      expect(
        r,
        isA<DecodeSuccess>().having((r) => r.code.text, 'text', 'Ã©AéÃ©Aé'),
      );
    },
  );
}
