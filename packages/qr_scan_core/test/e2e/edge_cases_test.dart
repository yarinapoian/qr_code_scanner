@Tags(['e2e'])
library;

import 'dart:typed_data';

import 'package:qr/qr.dart' show InputTooLongException;
import 'package:qr_scan_core/qr_scan_core.dart';
import 'package:test/test.dart';

import '../support/corners.dart';
import '../support/mask_penalty.dart';
import '../support/oracle_qr.dart';
import '../support/symbols.dart';
import '../support/synthetic_photo.dart';

String atCapacity(String unit, int version, OracleEc ec) {
  var lo = 0;
  var hi = 8000;
  while (lo < hi) {
    final mid = (lo + hi + 1) ~/ 2;
    try {
      final s = oracleEncode(unit * mid, ec: ec, minVersion: version);
      if (s.version == version) {
        lo = mid;
      } else {
        hi = mid - 1;
      }
    } on InputTooLongException {
      hi = mid - 1;
    }
  }
  return unit * lo;
}

String scanText(SyntheticPhoto p) {
  final code = QrScanner().scan(p.image).codes.single;
  expectCornersNear(code, p.placements.single);
  return code.text;
}

Matcher decodesTo(String text) {
  return isA<DecodeSuccess>().having((r) => r.code.text, 'text', text);
}

int worstMask(String text, int version) {
  var worst = 0;
  var worstPenalty = -1;
  for (var mask = 0; mask < 8; mask++) {
    final rows = oracleEncode(text, minVersion: version, mask: mask).rows;
    final penalty = maskPenalty(rows);
    if (penalty > worstPenalty) {
      worstPenalty = penalty;
      worst = mask;
    }
  }
  return worst;
}

LuminanceImage croppedWidth(SyntheticPhoto p, double keep) {
  final w = p.image.width;
  final h = p.image.height;
  final cw = (w * keep).round();
  final out = Uint8List(cw * h);
  for (var y = 0; y < h; y++) {
    out.setRange(y * cw, (y + 1) * cw, p.image.bytes, y * w);
  }
  return LuminanceImage(cw, h, out);
}

SyntheticPhoto sceneWithDecoys(BitMatrix code, List<Point> decoyCentres) {
  final fake = BitMatrix.parse('''
#######
#.....#
#.###.#
#.###.#
#.###.#
#.....#
#######
''');
  final placements = <Placement>[
    Placement(
      code,
      poseCorners(
        code.width,
        const Pose(moduleSize: 4, rotationDeg: 10),
        200,
        200,
      ),
    ),
  ];
  for (final c in decoyCentres) {
    placements.add(
      Placement(
        fake,
        poseCorners(7, const Pose(moduleSize: 4), c.x, c.y),
        quietZone: 1,
      ),
    );
  }
  return renderScene(
    420,
    420,
    placements,
    options: const PhotoOptions(clutter: 25, seed: 9),
  );
}

void main() {
  group('design doc §5 edge cases', () {
    for (final (unit, v, ec) in [
      ('7', 1, OracleEc.l),
      ('A', 2, OracleEc.h),
      ('b', 5, OracleEc.q),
      ('9', 10, OracleEc.m),
    ]) {
      final text = atCapacity(unit, v, ec);

      test(
        'data at the capacity of v$v-${ec.name} ("$unit" × ${text.length}) fits v$v',
        () {
          expect(oracleEncode(text, ec: ec, minVersion: v).version, v);
        },
      );

      test('data at the capacity of v$v-${ec.name}: matrix decodes', () {
        final s = oracleEncode(text, ec: ec, minVersion: v);

        expect(QrMatrixDecoder.decode(matrixOf(s)), decodesTo(text));
      });

      test('data at the capacity of v$v-${ec.name}: photo scans', () {
        final s = oracleEncode(text, ec: ec, minVersion: v);
        final photo = renderCode(
          matrixOf(s),
          pose: const Pose(moduleSize: 4, rotationDeg: 15),
        );

        expect(scanText(photo), text);
      });
    }

    test('version 40 at capacity: matrix decodes', () {
      final text = atCapacity('Q', 40, OracleEc.h);
      final s = oracleEncode(text, ec: OracleEc.h, minVersion: 40);

      expect(QrMatrixDecoder.decode(matrixOf(s)), decodesTo(text));
    });

    test('version 40 at capacity from a photo', () {
      final text = atCapacity('Q', 40, OracleEc.h);
      final s = oracleEncode(text, ec: OracleEc.h, minVersion: 40);
      final photo = renderCode(
        matrixOf(s),
        pose: const Pose(moduleSize: 4, rotationDeg: 8),
      );

      expect(scanText(photo), text);
    }, tags: ['slow']);

    test('empty data: matrix decodes', () {
      expect(QrMatrixDecoder.decode(matrixOf(oracleEncode(''))), decodesTo(''));
    });

    test('empty data: photo scans', () {
      expect(scanText(renderCode(matrixOf(oracleEncode('')))), '');
    });

    for (final text in [
      'ABC123xyz',
      'Оплата: 125,50 грн',
      'Привіт 👋🏽 world 🌍',
      '0042FF',
      'ÄÖÜ ß € ✓',
    ]) {
      test('mixed text "$text" scans', () {
        final photo = renderCode(
          matrixOf(oracleEncode(text, minVersion: 3)),
          pose: const Pose(moduleSize: 4, rotationDeg: 33),
        );

        expect(scanText(photo), text);
      });
    }

    for (final v in [2, 6, 10]) {
      test('ISO 18004 §7.8.3: worst-penalty mask still reads (v$v)', () {
        final text = 'WORST MASK $v';
        final s = oracleEncode(text, minVersion: v, mask: worstMask(text, v));
        final photo = renderCode(
          matrixOf(s),
          pose: const Pose(moduleSize: 4, rotationDeg: 12),
        );

        expect(scanText(photo), text);
      });
    }

    for (final keep in [0.95, 0.9, 0.85, 0.8, 0.7, 0.6, 0.5]) {
      test(
        'code cut by the frame to ${(keep * 100).round()} %: NotFound or the correct text',
        () {
          final s = oracleEncode('CROPPED', ec: OracleEc.h, minVersion: 4);
          final photo = renderCode(
            matrixOf(s),
            pose: const Pose(moduleSize: 4, rotationDeg: 30),
          );

          final r = QrScanner().scan(croppedWidth(photo, keep));

          if (r.codes.isEmpty) {
            expect(r.failure, const NotFound());
          } else {
            expect(r.codes.single.text, 'CROPPED');
          }
        },
      );
    }

    test('fake finder patterns and clutter in the background', () {
      final code = matrixOf(oracleEncode('REAL ONE', minVersion: 3));
      final photo = sceneWithDecoys(code, const [
        Point(50, 50),
        Point(360, 60),
        Point(60, 350),
        Point(370, 360),
        Point(300, 40),
      ]);

      final r = QrScanner().scan(photo.image);

      expect(r.codes.map((c) => c.text), ['REAL ONE']);
    });

    test('inverted (light-on-dark) code', () {
      final p = invertPhoto(
        renderCode(matrixOf(oracleEncode('INVERTED', minVersion: 2))),
      );

      expect(scanText(p), 'INVERTED');
    });

    test('mirrored code', () {
      final p = mirrorPhoto(
        renderCode(
          matrixOf(oracleEncode('MIRRORED', minVersion: 5)),
          pose: const Pose(moduleSize: 4, rotationDeg: 20),
        ),
      );

      final c = QrScanner().scan(p.image).codes.single;

      expect(c.text, 'MIRRORED');
      expect(c.mirrored, isTrue);
    });

    test('several codes on one photo', () {
      final placements = <Placement>[];
      for (var i = 0; i < 4; i++) {
        placements.add(
          Placement(
            matrixOf(oracleEncode('CODE-$i', minVersion: 2 + i)),
            poseCorners(
              25 + 4 * i,
              Pose(moduleSize: 4, rotationDeg: i * 25.0),
              130.0 + (i % 2) * 260,
              130.0 + (i ~/ 2) * 260,
            ),
          ),
        );
      }

      final r = QrScanner().scan(renderScene(520, 520, placements).image);

      expect(r.codes.map((c) => c.text).toSet(), {
        'CODE-0',
        'CODE-1',
        'CODE-2',
        'CODE-3',
      });
    });

    test('ISO 18004 §7.9: one damaged format-info copy still reads', () {
      final m = matrixOf(oracleEncode('ONE COPY', minVersion: 2));
      for (var x = 0; x <= 5; x++) {
        m.flip(x, 8);
      }
      m.flip(8, 2);

      expect(scanText(renderCode(m)), 'ONE COPY');
    });
  });
}
