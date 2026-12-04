import '../common/geometry.dart';
import 'perspective_transform.dart';

/// Least-squares homographies from module coordinates to pixels over many
/// pairs, with point normalisation; `robust` refits without outliers.
abstract final class HomographyFit {
  static const int minPairsAfterOutliers = 6;

  static PerspectiveTransform? robust(
    List<Point> modulePoints,
    List<Point> pixelPoints, {
    List<double>? weights,
    required double maxResidualPixels,
  }) {
    final first = leastSquares(modulePoints, pixelPoints, weights: weights);
    if (first == null) return null;

    final keptModules = <Point>[];
    final keptPixels = <Point>[];
    final keptWeights = <double>[];
    for (var i = 0; i < modulePoints.length; i++) {
      final residual = first
          .applyPoint(modulePoints[i])
          .distanceTo(pixelPoints[i]);
      if (residual > maxResidualPixels) continue;

      keptModules.add(modulePoints[i]);
      keptPixels.add(pixelPoints[i]);
      if (weights == null) {
        keptWeights.add(1);
      } else {
        keptWeights.add(weights[i]);
      }
    }

    final noOutliers = keptModules.length == modulePoints.length;
    if (noOutliers || keptModules.length < minPairsAfterOutliers) return first;
    final refit = leastSquares(keptModules, keptPixels, weights: keptWeights);
    return refit ?? first;
  }

  static PerspectiveTransform? leastSquares(
    List<Point> modulePoints,
    List<Point> pixelPoints, {
    List<double>? weights,
  }) {
    if (modulePoints.length != pixelPoints.length) {
      throw ArgumentError('module and pixel lists differ in length');
    }

    final moduleNorm = _Normalisation.of(modulePoints);
    final pixelNorm = _Normalisation.of(pixelPoints);
    final normal = List.generate(8, (_) => List<double>.filled(9, 0));

    for (var k = 0; k < modulePoints.length; k++) {
      final x = moduleNorm.normalise(modulePoints[k]);
      final u = pixelNorm.normalise(pixelPoints[k]);
      var w = 1.0;
      if (weights != null) w = weights[k];
      _addRow(normal, [x.x, x.y, 1, 0, 0, 0, -x.x * u.x, -x.y * u.x], u.x, w);
      _addRow(normal, [0, 0, 0, x.x, x.y, 1, -x.x * u.y, -x.y * u.y], u.y, w);
    }

    final h = PerspectiveTransform.solve(normal);
    if (h == null) return null;
    return _denormalise(h, moduleNorm, pixelNorm);
  }

  static void _addRow(
    List<List<double>> normal,
    List<double> row,
    double rhs,
    double weight,
  ) {
    for (var i = 0; i < 8; i++) {
      for (var j = 0; j < 8; j++) {
        normal[i][j] += weight * row[i] * row[j];
      }
      normal[i][8] += weight * row[i] * rhs;
    }
  }

  static PerspectiveTransform? _denormalise(
    List<double> h,
    _Normalisation module,
    _Normalisation pixel,
  ) {
    final fm = module.centre;
    final fs = module.scale;
    final tm = pixel.centre;
    final ts = pixel.scale;

    final hn = [h[0], h[1], h[2], h[3], h[4], h[5], h[6], h[7], 1.0];
    final toNormalModule = [
      fs,
      0.0,
      -fs * fm.x,
      0.0,
      fs,
      -fs * fm.y,
      0.0,
      0.0,
      1.0,
    ];
    final fromNormalPixel = [
      1 / ts,
      0.0,
      tm.x,
      0.0,
      1 / ts,
      tm.y,
      0.0,
      0.0,
      1.0,
    ];
    final m = _mul(fromNormalPixel, _mul(hn, toNormalModule));
    if (m[8].abs() < 1e-12) return null;

    final k = 1 / m[8];
    return PerspectiveTransform(
      m[0] * k,
      m[1] * k,
      m[2] * k,
      m[3] * k,
      m[4] * k,
      m[5] * k,
      m[6] * k,
      m[7] * k,
    );
  }

  static List<double> _mul(List<double> a, List<double> b) {
    final out = List<double>.filled(9, 0);
    for (var r = 0; r < 3; r++) {
      for (var c = 0; c < 3; c++) {
        out[r * 3 + c] =
            a[r * 3] * b[c] + a[r * 3 + 1] * b[3 + c] + a[r * 3 + 2] * b[6 + c];
      }
    }
    return out;
  }
}

class _Normalisation {
  _Normalisation(this.centre, this.scale);

  factory _Normalisation.of(List<Point> pts) {
    var cx = 0.0;
    var cy = 0.0;
    for (final p in pts) {
      cx += p.x;
      cy += p.y;
    }
    final centre = Point(cx / pts.length, cy / pts.length);

    var spread = 0.0;
    for (final p in pts) {
      spread += (p - centre).length;
    }
    spread /= pts.length;
    return _Normalisation(centre, spread == 0 ? 1 : 1 / spread);
  }

  final Point centre;

  final double scale;

  Point normalise(Point p) => (p - centre) * scale;
}
