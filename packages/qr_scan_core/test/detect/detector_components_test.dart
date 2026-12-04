@Tags(['unit'])
library;

import 'package:qr_scan_core/qr_scan_core.dart';
import 'package:qr_scan_core/src/common/version.dart';
import 'package:qr_scan_core/src/detect/alignment_grid.dart';
import 'package:qr_scan_core/src/detect/alignment_pattern.dart';
import 'package:qr_scan_core/src/detect/detector.dart';
import 'package:qr_scan_core/src/detect/finder_edges.dart';
import 'package:qr_scan_core/src/detect/finder_pattern.dart';
import 'package:qr_scan_core/src/detect/finder_selection.dart';
import 'package:qr_scan_core/src/detect/grid_sampler.dart';
import 'package:qr_scan_core/src/detect/perspective_transform.dart';
import 'package:qr_scan_core/src/detect/timing_pattern.dart';
import 'package:qr_scan_core/src/image/binarizer.dart';
import 'package:test/test.dart';

import '../support/oracle_qr.dart';
import '../support/symbols.dart';
import '../support/synthetic_photo.dart';

class Scene {
  Scene(this.photo, this.barrel)
    : symbol = photo.placements.single.symbol,
      binary = const LocalBlockBinarizer().binarize(photo.image);

  final SyntheticPhoto photo;

  final double barrel;

  final BitMatrix symbol;

  final BitMatrix binary;

  int get n => symbol.width;

  Point truePixel(double moduleX, double moduleY) {
    final toImage = Homography.unitSquareTo(
      photo.placements.single.corners.points,
    );
    final flat = toImage.apply(moduleX / n, moduleY / n);
    final image = photo.image;
    return LensDistortion(image.width, image.height, barrel).distort(flat);
  }

  double get moduleSize {
    final c = photo.placements.single.corners;
    return c.topLeft.distanceTo(c.topRight) / n;
  }

  FinderTriplet trueTriplet() {
    final far = n - 3.5;
    final tl = truePixel(3.5, 3.5);
    final tr = truePixel(far, 3.5);
    final bl = truePixel(3.5, far);
    return FinderTriplet(
      FinderPattern(tl.x, tl.y, moduleSize),
      FinderPattern(tr.x, tr.y, moduleSize),
      FinderPattern(bl.x, bl.y, moduleSize),
      0,
    );
  }
}

Scene sceneOf(
  String text,
  int version, {
  Pose pose = const Pose(moduleSize: 4, rotationDeg: 12, tiltXDeg: 10),
  double barrel = 0,
}) {
  final photo = renderCode(
    matrixOf(oracleEncode(text, minVersion: version)),
    pose: pose,
    options: PhotoOptions(barrel: barrel),
  );
  return Scene(photo, barrel);
}

void main() {
  for (final v in [1, 3, 6, 10, 20]) {
    test(
      'timing patterns count the size of a v$v symbol in both directions',
      () {
        final s = sceneOf('TIMING', v);
        final t = s.trueTriplet();
        final reader = TimingPatternReader(s.binary);

        final row = reader.read(
          t.topLeft.point,
          t.topRight.point,
          t.bottomLeft.point,
          s.moduleSize,
        );
        final column = reader.read(
          t.topLeft.point,
          t.bottomLeft.point,
          t.topRight.point,
          s.moduleSize,
        );

        expect(row, s.n);
        expect(column, s.n);
      },
    );

    test('the size estimate of a v$v symbol puts the true size first', () {
      final s = sceneOf('SIZE', v);

      final sizes = Detector(s.binary)
          .candidateDimensions(s.trueTriplet(), s.moduleSize);

      expect(sizes.first, s.n);
    });
  }

  for (final v in [2, 4, 6]) {
    test(
      'the alignment pattern of v$v is found within half a module from 2 modules off',
      () {
        final s = sceneOf('ALIGN', v);
        final far = s.n - 6.5;
        final truth = s.truePixel(far, far);
        final guess = truth + Point(2 * s.moduleSize, -2 * s.moduleSize);

        final found = AlignmentPatternFinder(
          s.binary,
          s.moduleSize,
        ).find(guess.x, guess.y, 4);

        expect(found, isNotNull);
        expect(found!.distanceTo(truth), lessThanOrEqualTo(s.moduleSize / 2));
      },
    );
  }

  for (final v in [1, 5, 12]) {
    test('sampling a v$v photo with the true transform gives the symbol', () {
      final s = sceneOf('SAMPLE', v);
      final n = s.n.toDouble();
      final transform = PerspectiveTransform.fromPoints(
        [const Point(0, 0), Point(n, 0), Point(n, n), Point(0, n)],
        [
          s.truePixel(0, 0),
          s.truePixel(n, 0),
          s.truePixel(n, n),
          s.truePixel(0, n),
        ],
      )!;

      final sampled = GridSampler.sample(
        s.binary,
        s.n,
        GridSampler.global(transform),
      );

      expect(sampled, s.symbol);
    });
  }

  for (final v in [7, 10, 14, 20, 25]) {
    for (final barrel in [0.0, 0.05]) {
      test(
        'alignment grid of v$v (barrel $barrel): every grid point within half a module',
        () {
          final s = sceneOf('GRID $v', v, barrel: barrel);
          final version = Version.byNumber(v);
          final t = s.trueTriplet();

          final grid = AlignmentGrid.discover(
            AlignmentPatternFinder(s.binary, s.moduleSize),
            version,
            t,
            FinderEdgeEstimator(s.binary),
            s.moduleSize,
          );
          final mapper = grid.piecewiseMapper()!;

          for (var i = 0; i < grid.lineCount; i++) {
            for (var j = 0; j < grid.lineCount; j++) {
              final module = grid.moduleCentre(i, j);
              final truth = s.truePixel(module.x, module.y);
              expect(
                mapper(module.x, module.y).distanceTo(truth),
                lessThanOrEqualTo(s.moduleSize / 2),
                reason: 'grid point ($i, $j)',
              );
            }
          }
        },
      );
    }

    test(
      'v$v with barrel distortion 0.05: the piecewise transform alone decodes',
      () {
        final s = sceneOf('LENS $v', v, barrel: 0.05);

        final detection = Detector(s.binary).detect(s.trueTriplet());

        final candidates = switch (detection) {
          DetectionSampled(:final candidates) => candidates,
          DetectionRejected() => const <DetectedSymbol>[],
        };
        final piecewise = candidates
            .where((c) => c.piecewise && c.dimension == s.n)
            .single;
        final r = QrMatrixDecoder.decode(piecewise.modules);
        expect(
          r,
          isA<DecodeSuccess>().having((r) => r.code.text, 'text', 'LENS $v'),
        );
      },
    );
  }

  test('alignment grid without any anchor but the finders falls back to the affine frame', () {
    final blank = BitMatrix(400, 400);
    const tl = Point(100, 100);
    const tr = Point(300, 120);
    const bl = Point(80, 300);
    const t = FinderTriplet(
      FinderPattern(100, 100, 5),
      FinderPattern(300, 120, 5),
      FinderPattern(80, 300, 5),
      0,
    );
    final version = Version.byNumber(7);
    final span = version.size - 7.0;

    final grid = AlignmentGrid.discover(
      AlignmentPatternFinder(blank, 5),
      version,
      t,
      FinderEdgeEstimator(blank),
      5,
    );

    for (var i = 0; i < grid.lineCount; i++) {
      for (var j = 0; j < grid.lineCount; j++) {
        final m = grid.moduleCentre(i, j);
        final s = (m.x - 3.5) / span;
        final u = (m.y - 3.5) / span;
        final expected = tl + (tr - tl) * s + (bl - tl) * u;
        expect(
          grid.predictedOrFound(i, j).distanceTo(expected),
          lessThan(1e-9),
        );
      }
    }
  });
}
