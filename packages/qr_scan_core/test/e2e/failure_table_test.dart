@Tags(['e2e'])
library;

import 'dart:typed_data';

import 'package:qr_scan_core/qr_scan_core.dart';
import 'package:qr_scan_core/src/common/version.dart';
import 'package:test/test.dart';

import '../support/fixtures.dart';
import '../support/oracle_qr.dart';
import '../support/symbols.dart';
import '../support/synthetic_photo.dart';

ScanFailure? decodeFailure(BitMatrix m) {
  switch (QrMatrixDecoder.decode(m)) {
    case DecodeSuccess():
      return null;
    case DecodeFailure(:final failure):
      return failure;
  }
}

ScanReport scanPhotoOf(BitMatrix m) {
  return QrScanner().scan(renderCode(m).image);
}

BitMatrix bothFormatCopiesDestroyed() {
  final m = matrixOf(oracleEncode('FORMAT', minVersion: 2, mask: 2));
  final n = m.height;
  for (var x = 0; x <= 4; x++) {
    m.flip(x, 8);
  }
  for (var y = n - 1; y >= n - 5; y--) {
    m.flip(8, y);
  }
  return m;
}

BitMatrix withVersionInfoOf(BitMatrix target, BitMatrix source) {
  final n = target.width;
  final s = source.width;
  for (var i = 0; i < 6; i++) {
    for (var j = 0; j < 3; j++) {
      _copy(source, i, s - 11 + j, target, i, n - 11 + j);
      _copy(source, s - 11 + j, i, target, n - 11 + j, i);
    }
  }
  return target;
}

void _copy(BitMatrix from, int fx, int fy, BitMatrix to, int tx, int ty) {
  if (from.get(fx, fy) != to.get(tx, ty)) to.flip(tx, ty);
}

BitMatrix tooManyErrorsInFirstBlock() {
  final m = matrixOf(oracleEncode('TOO MANY ERRORS', ec: OracleEc.m));
  final v = Version.byNumber(1);
  for (var i = 0; i < 6; i++) {
    corruptCodeword(m, v, i, 0xFF);
  }
  return m;
}

BitMatrix fixtureMatrix(String label) {
  for (final f in loadFixtures()) {
    if (f.label == label) return f.matrix;
  }
  throw StateError('no fixture $label');
}

void main() {
  group('design doc failure table, matrix decoder', () {
    test('GeometryRejected: matrix is not square', () {
      expect(
        decodeFailure(BitMatrix(21, 25)),
        const GeometryRejected('matrix is not square'),
      );
    });

    test('GeometryRejected: 22 is not a valid symbol size', () {
      expect(
        decodeFailure(BitMatrix.square(22)),
        const GeometryRejected('invalid symbol size 22'),
      );
    });

    test(
      'ISO 18004 §7.9: FormatInfoUnreadable when both copies are >3 bits off',
      () {
        expect(
          decodeFailure(bothFormatCopiesDestroyed()),
          const FormatInfoUnreadable(),
        );
      },
    );

    test('ISO 18004 §7.10: VersionMismatch when the version word is of v8 in a v7 symbol', () {
      final v7 = matrixOf(oracleEncode('VERSION', minVersion: 7));
      final v8 = matrixOf(oracleEncode('VERSION', minVersion: 8));

      expect(
        decodeFailure(withVersionInfoOf(v7, v8)),
        const VersionMismatch(versionFromInfo: 8, versionFromSize: 7),
      );
    });

    test(
      'ISO 18004 §7.10: both version copies unreadable → the size decides (D9)',
      () {
        final m = matrixOf(oracleEncode('NO VERSION WORD', minVersion: 7));
        final n = m.width;
        for (var i = 0; i < 6; i++) {
          m.flip(i, n - 11);
          m.flip(n - 11, i);
        }

        final r = QrMatrixDecoder.decode(m);

        expect(r, isA<DecodeSuccess>());
        expect((r as DecodeSuccess).code.text, 'NO VERSION WORD');
        expect(r.code.version, 7);
      },
    );

    test(
      'ISO 18004 §7.5.2: TooManyErrors with 6 errors in a 1-M block (t = 5)',
      () {
        expect(
          decodeFailure(tooManyErrorsInFirstBlock()),
          const TooManyErrors(blockIndex: 0),
        );
      },
    );

    test('MalformedData: unknown mode indicator (segno fixture)', () {
      expect(
        decodeFailure(fixtureMatrix('hanzi (GB 2312, not in ISO 18004)')),
        const MalformedData('unknown mode indicator 13'),
      );
    });

    test('UnsupportedMode: Kanji (segno fixture)', () {
      expect(decodeFailure(fixtureMatrix('kanji')), isA<UnsupportedMode>());
    });
  });

  group('design doc failure table, scanner', () {
    test('NotFound: a photo without a code', () {
      final r = QrScanner().scan(LuminanceImage(64, 64, Uint8List(64 * 64)));

      expect(r.codes, isEmpty);
      expect(r.failure, const NotFound());
    });

    test('NotFound: a code cut in half by the frame', () {
      final photo = renderCode(matrixOf(oracleEncode('CUT', minVersion: 2)));
      final w = photo.image.width;
      final h = photo.image.height ~/ 2;
      final top = LuminanceImage(
        w,
        h,
        Uint8List.sublistView(photo.image.bytes, 0, w * h),
      );

      final r = QrScanner().scan(top);

      expect(r.codes, isEmpty);
      expect(r.failure, const NotFound());
    });

    test('FormatInfoUnreadable', () {
      final r = scanPhotoOf(bothFormatCopiesDestroyed());

      expect(r.codes, isEmpty);
      expect(r.failure, const FormatInfoUnreadable());
    });

    test('TooManyErrors', () {
      final r = scanPhotoOf(tooManyErrorsInFirstBlock());

      expect(r.codes, isEmpty);
      expect(r.failure, const TooManyErrors(blockIndex: 0));
    });

    test('MalformedData', () {
      final r = scanPhotoOf(fixtureMatrix('hanzi (GB 2312, not in ISO 18004)'));

      expect(r.codes, isEmpty);
      expect(r.failure, const MalformedData('unknown mode indicator 13'));
    });

    test('UnsupportedMode', () {
      final r = scanPhotoOf(fixtureMatrix('kanji'));

      expect(r.codes, isEmpty);
      expect(r.failure, isA<UnsupportedMode>());
    });
  });

  group('programmer errors throw ArgumentError', () {
    test('LuminanceImage', () {
      expect(() => LuminanceImage(-1, 1, Uint8List(0)), throwsArgumentError);
      expect(() => LuminanceImage(2, 2, Uint8List(3)), throwsArgumentError);
    });

    test('LuminanceImage.fromYPlane', () {
      expect(
        () => LuminanceImage.fromYPlane(4, 2, Uint8List(8), rowStride: 3),
        throwsArgumentError,
      );
      expect(
        () => LuminanceImage.fromYPlane(4, 2, Uint8List(7)),
        throwsArgumentError,
      );
    });

    test('LuminanceImage.fromRgba', () {
      expect(
        () => LuminanceImage.fromRgba(-1, 1, Uint8List(0)),
        throwsArgumentError,
      );
      expect(
        () => LuminanceImage.fromRgba(2, 2, Uint8List(15)),
        throwsArgumentError,
      );
    });

    test('BitMatrix', () {
      expect(() => BitMatrix(-1, 3), throwsArgumentError);
      expect(
        () => BitMatrix.fromRows([
          [true, false],
          [true],
        ]),
        throwsArgumentError,
      );
    });

    test('ScanOptions values are checked by QrScanner', () {
      expect(
        () => QrScanner(options: const ScanOptions(maxCodes: 0)),
        throwsArgumentError,
      );
      expect(
        () => QrScanner(options: const ScanOptions(downscaleAbove: 0)),
        throwsArgumentError,
      );
    });
  });
}
