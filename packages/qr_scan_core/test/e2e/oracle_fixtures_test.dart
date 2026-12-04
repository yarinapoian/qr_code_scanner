@Tags(['e2e'])
library;

import 'package:qr_scan_core/qr_scan_core.dart';
import 'package:test/test.dart';

import '../support/fixtures.dart';

void checkResult(Fixture f, DecodeResult r) {
  if (f.expect.containsKey('text')) {
    var success = isA<DecodeSuccess>()
        .having((r) => r.code.text, 'text', f.expect['text'])
        .having((r) => r.code.version, 'version', f.version)
        .having((r) => r.code.ecLevel.name, 'ecLevel', f.ec);
    final mask = f.mask;
    if (mask != null) {
      success = success.having((r) => r.code.mask, 'mask', mask);
    }
    expect(r, success);
  } else {
    expect(
      r,
      isA<DecodeFailure>()
          .having(
            (r) => r.failure.runtimeType.toString(),
            'kind',
            f.expect['failure'],
          )
          .having(
            (r) => r.failure.toString(),
            'detail',
            contains(f.expect['detail']! as String),
          ),
    );
  }
}

void main() {
  final fixtures = loadFixtures();

  test('fixtures come from both segno and qrencode', () {
    expect(fixtures.map((f) => f.source).toSet(), {'segno', 'qrencode'});
  });

  for (final f in fixtures) {
    test('matrix decoder reads $f as the encoder intended', () {
      checkResult(f, QrMatrixDecoder.decode(f.matrix));
    });
  }
}
