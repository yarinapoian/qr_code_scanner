@Tags(['unit'])
library;

import 'dart:math';

import 'package:qr_scan_core/src/common/geometry.dart';
import 'package:qr_scan_core/src/detect/homography_fit.dart';
import 'package:test/test.dart';

import '../support/synthetic_photo.dart';

Homography randomPhotoOfModules(Random rnd) {
  Point jitter(double x, double y) {
    return Point(
      x + rnd.nextDouble() * 60 - 30,
      y + rnd.nextDouble() * 60 - 30,
    );
  }

  return Homography.unitSquareTo([
    jitter(50, 40),
    jitter(300, 60),
    jitter(320, 330),
    jitter(40, 300),
  ]);
}

List<Point> moduleGrid() {
  final out = <Point>[];
  for (var y = 0; y <= 4; y++) {
    for (var x = 0; x <= 4; x++) {
      out.add(Point(x * 5.0 + 0.5, y * 5.0 + 0.5));
    }
  }
  return out;
}

void main() {
  test(
    'least squares recovers the closed-form homography from 25 exact pairs',
    () {
      final rnd = Random(7);
      for (var k = 0; k < 50; k++) {
        final oracle = randomPhotoOfModules(rnd);
        final modules = moduleGrid();
        final pixels = <Point>[];
        for (final m in modules) {
          pixels.add(oracle.apply(m.x / 21, m.y / 21));
        }

        final fit = HomographyFit.leastSquares(modules, pixels)!;

        for (final probe in [
          const Point(0, 0),
          const Point(21, 21),
          const Point(3, 17),
        ]) {
          final want = oracle.apply(probe.x / 21, probe.y / 21);
          expect(fit.applyPoint(probe).distanceTo(want), lessThan(1e-6));
        }
      }
    },
  );

  test('the robust fit drops a 40 px outlier that the plain fit follows', () {
    final oracle = randomPhotoOfModules(Random(8));
    final modules = moduleGrid();
    final pixels = <Point>[];
    for (final m in modules) {
      pixels.add(oracle.apply(m.x / 21, m.y / 21));
    }
    pixels[12] = pixels[12] + const Point(40, 0);
    const probe = Point(10.5, 10.5);
    final want = oracle.apply(probe.x / 21, probe.y / 21);

    final plain = HomographyFit.leastSquares(modules, pixels)!;
    final robust = HomographyFit.robust(modules, pixels, maxResidualPixels: 5)!;

    expect(plain.applyPoint(probe).distanceTo(want), greaterThan(0.5));
    expect(robust.applyPoint(probe).distanceTo(want), lessThan(1e-6));
  });

  test('weights pull the fit toward the heavier pairs', () {
    final oracle = randomPhotoOfModules(Random(9));
    final modules = moduleGrid();
    final pixels = <Point>[];
    final weights = <double>[];
    for (final m in modules) {
      pixels.add(oracle.apply(m.x / 21, m.y / 21));
      weights.add(1);
    }
    pixels[0] = pixels[0] + const Point(20, 20);
    weights[0] = 1e-9;

    final fit = HomographyFit.leastSquares(modules, pixels, weights: weights)!;

    final want = oracle.apply(0.5 / 21, 0.5 / 21);
    expect(fit.applyPoint(modules[0]).distanceTo(want), lessThan(1e-3));
  });

  test('guard: module and pixel lists of different length', () {
    expect(
      () => HomographyFit.leastSquares([const Point(0, 0)], const []),
      throwsArgumentError,
    );
  });
}
