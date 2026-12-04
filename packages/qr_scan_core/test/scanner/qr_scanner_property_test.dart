@Tags(['property'])
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:kiri_check/kiri_check.dart';
import 'package:qr_scan_core/qr_scan_core.dart';
import 'package:test/test.dart';

import '../support/corners.dart';
import '../support/oracle_qr.dart';
import '../support/symbols.dart';
import '../support/synthetic_photo.dart';
import '../support/text_gen.dart';

const seed = 20261116;

Arbitrary<(String, int, int, Pose, PhotoOptions)> mvpPhoto() => combine5(
  anyText(maxLength: 40),
  integer(min: 1, max: 40),
  integer(min: 0, max: 3),
  combine4(
    float(min: 3.5, max: 7),
    float(min: 0, max: 360),
    float(min: 0, max: 30),
    float(min: 0, max: 360),
  ).map((t) => tiltedPose(t.$1, t.$2, t.$3, t.$4)),
  combine4(
    float(min: 0, max: 10),
    integer(min: 0, max: 1),
    float(min: 0, max: 0.5),
    integer(min: 0, max: 1 << 30),
  ).map(
    (t) => PhotoOptions(
      noiseSigma: t.$1,
      blurRadius: t.$2,
      gradient: t.$3,
      seed: t.$4,
    ),
  ),
);

Pose tiltedPose(
  double moduleSize,
  double rotation,
  double tilt,
  double towards,
) {
  final direction = towards * math.pi / 180;
  return Pose(
    moduleSize: moduleSize,
    rotationDeg: rotation,
    tiltXDeg: tilt * math.cos(direction),
    tiltYDeg: tilt * math.sin(direction),
  );
}

SyntheticPhoto basePhoto(String text, int v, double rot) {
  return renderCode(
    matrixOf(oracleEncode(text, minVersion: v)),
    pose: Pose(moduleSize: 4, rotationDeg: rot, tiltXDeg: 10),
  );
}

void variantProperty(
  String name,
  int seedOffset,
  SyntheticPhoto Function(SyntheticPhoto) variant,
) {
  property('$name does not change the text, and corners follow', () {
    forAll(
      combine3(
        anyText(maxLength: 30),
        integer(min: 1, max: 15),
        float(min: 0, max: 360),
      ),
      (t) {
        final (text, v, rot) = t;
        final photo = variant(basePhoto(text, v, rot));

        final code = QrScanner().scan(photo.image).codes.single;

        expect(code.text, text);
        expectCornersNear(code, photo.placements.single);
      },
      seed: seed + seedOffset,
      maxExamples: 15,
    );
  });
}

int sheetGap(int choice, int version) {
  if (choice == 7) return 4 * version + 3;
  return 4 + choice;
}

void main() {
  variantProperty('the photo as rendered', 10, (p) => p);
  variantProperty('rotation by 90°', 11, rotatePhoto90);
  variantProperty('inversion', 12, invertPhoto);
  variantProperty('mirroring', 13, mirrorPhoto);
  variantProperty(
    'inversion and mirroring',
    14,
    (p) => invertPhoto(mirrorPhoto(p)),
  );

  property(
    'text → QR → synthetic photo within MVP → scanner returns the same text',
    () {
      forAll(
        mvpPhoto(),
        (t) {
          final (text, v, ec, pose, options) = t;
          final s = oracleEncode(text, ec: OracleEc.values[ec], minVersion: v);
          final p = renderCode(matrixOf(s), pose: pose, options: options);
          final r = QrScanner().scan(p.image);
          expect(
            r.codes,
            hasLength(1),
            reason: 'v${s.version} $pose ${r.failure}',
          );
          expect(r.codes.single.text, text);
          expectCornersNear(r.codes.single, p.placements.single);
        },
        seed: seed,
        maxExamples: 60,
      );
    },
  );

  property('K non-overlapping codes on one photo give exactly K results', () {
    forAll(
      combine3(
        integer(min: 1, max: 4),
        integer(min: 1, max: 6),
        float(min: 0, max: 90),
      ),
      (t) {
        final (k, v, rot) = t;
        final placements = <Placement>[];
        for (var i = 0; i < k; i++) {
          final m = matrixOf(oracleEncode('K$i of $k', minVersion: v + i));
          placements.add(
            Placement(
              m,
              poseCorners(
                m.width,
                Pose(moduleSize: 3.5, rotationDeg: rot + 40.0 * i),
                120.0 + (i % 2) * 240,
                120.0 + (i ~/ 2) * 240,
              ),
            ),
          );
        }
        final r = QrScanner().scan(renderScene(480, 480, placements).image);
        expect(r.codes.map((c) => c.text).toSet(), {
          for (var i = 0; i < k; i++) 'K$i of $k',
        });
        expect(r.codes, hasLength(k));
      },
      seed: seed + 2,
      maxExamples: 20,
    );
  });

  property(
    'K labels of one size on one tilted sheet give exactly K results',
    () {
      forAll(
        combine5(
          integer(min: 2, max: 4),
          integer(min: 2, max: 6),
          integer(min: 0, max: 7),
          float(min: -25, max: 25),
          combine2(float(min: -12, max: 12), float(min: 0, max: 360)),
        ),
        (t) {
          final (k, v, gapChoice, tiltX, rest) = t;
          final (tiltY, rot) = rest;
          final gap = sheetGap(gapChoice, v);
          final n = 17 + 4 * v;
          final side = 2 * n + gap;
          final pose = Pose(
            moduleSize: 3.5,
            tiltXDeg: tiltX,
            tiltYDeg: tiltY,
            rotationDeg: rot,
          );
          final sheet = Homography.unitSquareTo(
            poseCorners(side, pose, 300, 300).points,
          );
          Point at(int x, int y) => sheet.apply(x / side, y / side);

          final placements = <Placement>[];
          final expected = <String>{};
          for (var i = 0; i < k; i++) {
            final text = 'L$i';
            final m = matrixOf(oracleEncode(text, minVersion: v));
            final x0 = (i % 2) * (n + gap);
            final y0 = (i ~/ 2) * (n + gap);
            final corners = Quad(
              at(x0, y0),
              at(x0 + n, y0),
              at(x0 + n, y0 + n),
              at(x0, y0 + n),
            );
            placements.add(Placement(m, corners));
            expected.add(text);
          }

          final r = QrScanner().scan(renderScene(600, 600, placements).image);

          final got = <String>{};
          for (final c in r.codes) {
            got.add(c.text);
          }
          expect(got, expected, reason: 'v$v gap $gap failures ${r.failure}');
          expect(r.codes, hasLength(k));
          for (final c in r.codes) {
            expectCornersNear(c, placements[int.parse(c.text.substring(1))]);
          }
        },
        seed: seed + 3,
        maxExamples: 25,
      );
    },
  );

  property(
    'PP3: enlarging a photo k times keeps the text, corners scale by k',
    () {
      forAll(
        combine3(
          integer(min: 1, max: 6),
          float(min: 0, max: 360),
          integer(min: 1, max: 3),
        ),
        (t) {
          final (v, rot, extra) = t;
          final p = renderCode(
            matrixOf(oracleEncode('SCALE', minVersion: v)),
            pose: Pose(moduleSize: 4, rotationDeg: rot),
          );
          final k = 2048 ~/ p.image.width + extra;
          final big = enlarged(p, k);
          expect(big.image.width, greaterThan(2048));

          final small = QrScanner().scan(p.image).codes.single;
          final large = QrScanner().scan(big.image).codes.single;

          expect(large.text, small.text);
          expectCornersNear(large, big.placements.single);
          for (var i = 0; i < 4; i++) {
            final want = small.corners!.points[i] * k.toDouble();
            expect(
              large.corners!.points[i].distanceTo(want),
              lessThanOrEqualTo(moduleSizeOf(big.placements.single) / 2),
            );
          }
        },
        seed: seed + 4,
        maxExamples: 6,
      );
    },
  );
}

SyntheticPhoto enlarged(SyntheticPhoto p, int k) {
  final w = p.image.width;
  final h = p.image.height;
  final out = Uint8List(w * k * h * k);
  for (var y = 0; y < h * k; y++) {
    for (var x = 0; x < w * k; x++) {
      out[y * w * k + x] = p.image.bytes[(y ~/ k) * w + x ~/ k];
    }
  }

  final placements = <Placement>[];
  for (final pl in p.placements) {
    final c = pl.corners;
    final f = k.toDouble();
    final scaled = Quad(
      c.topLeft * f,
      c.topRight * f,
      c.bottomRight * f,
      c.bottomLeft * f,
    );
    placements.add(Placement(pl.symbol, scaled, quietZone: pl.quietZone));
  }
  return SyntheticPhoto(LuminanceImage(w * k, h * k, out), placements);
}
