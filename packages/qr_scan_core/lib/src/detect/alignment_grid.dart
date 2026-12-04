import '../common/geometry.dart';
import '../common/module_geometry.dart';
import '../common/version.dart';
import 'alignment_pattern.dart';
import 'finder_edges.dart';
import 'finder_selection.dart';
import 'grid_sampler.dart';
import 'homography_fit.dart';
import 'perspective_transform.dart';

class _Anchor {
  const _Anchor(this.module, this.pixel, this.weight);

  final Point module;

  final Point pixel;

  final double weight;
}

class _Cell {
  const _Cell(this.row, this.column);

  final int row;

  final int column;
}

/// The alignment centres of one symbol, indexed by (row, column) of
/// `Version.alignmentCenters`. Only this class knows the layout; the sampler
/// gets a finished mapper from [piecewiseMapper].
class AlignmentGrid {
  AlignmentGrid._(this._lines, this._pixels, this._found);

  final List<double> _lines;

  final List<List<Point>> _pixels;

  final List<List<bool>> _found;

  static const double searchAllowanceModules = 6;

  static const double maxShiftModules = 4.5;

  static const int minAnchorsForHomography = 5;

  static const double seedEdgeWeight = 0.3;

  static const double anchorFalloffModules = 40;

  static const double maxResidualModules = 1.5;

  int get lineCount => _lines.length;

  Point predictedOrFound(int row, int column) => _pixels[row][column];

  Point? found(int row, int column) {
    if (!_found[row][column]) return null;
    return _pixels[row][column];
  }

  Point moduleCentre(int row, int column) {
    return Point(_lines[column], _lines[row]);
  }

  static AlignmentGrid discover(
    AlignmentPatternFinder finder,
    Version version,
    FinderTriplet t,
    FinderEdgeEstimator edges,
    double moduleSize,
  ) {
    final lines = <double>[];
    for (final c in version.alignmentCenters) {
      lines.add(ModuleGeometry.moduleCentre(c));
    }
    final k = lines.length;

    final seeds = edges.correspondences(t, version.size, moduleSize);
    final anchors = <_Anchor>[];
    for (var i = 0; i < seeds.length; i++) {
      var weight = seedEdgeWeight;
      if (seeds.isFinderCentre(i)) weight = 1.0;
      anchors.add(_Anchor(seeds.modulePoints[i], seeds.pixelPoints[i], weight));
    }

    final tl = t.topLeft.point;
    final pixels = List.generate(k, (_) => List<Point>.filled(k, tl));
    final found = List.generate(k, (_) => List<bool>.filled(k, false));

    final order = _outwardOrder(k);
    for (var pass = 0; pass < 2; pass++) {
      for (final cell in order) {
        final i = cell.row;
        final j = cell.column;
        if (found[i][j]) continue;

        final module = Point(lines[j], lines[i]);
        final predicted = _predict(anchors, module, moduleSize);
        pixels[i][j] = predicted;
        if (ModuleGeometry.alignmentOverlapsFinder(i, j, k)) continue;

        final hit = finder.find(
          predicted.x,
          predicted.y,
          searchAllowanceModules,
        );
        if (hit == null) continue;
        if (hit.distanceTo(predicted) > maxShiftModules * moduleSize) continue;

        pixels[i][j] = hit;
        found[i][j] = true;
        anchors.add(_Anchor(module, hit, 1.0));
      }
    }

    _rejectInconsistentHits(anchors, lines, pixels, found, moduleSize);
    return AlignmentGrid._(lines, pixels, found);
  }

  static void _rejectInconsistentHits(
    List<_Anchor> anchors,
    List<double> lines,
    List<List<Point>> pixels,
    List<List<bool>> found,
    double moduleSize,
  ) {
    final k = lines.length;
    for (var i = 0; i < k; i++) {
      for (var j = 0; j < k; j++) {
        if (!found[i][j]) continue;

        final module = Point(lines[j], lines[i]);
        final others = <_Anchor>[];
        for (final a in anchors) {
          if (a.module != module) others.add(a);
        }
        final predicted = _predict(others, module, moduleSize);
        final shift = predicted.distanceTo(pixels[i][j]);
        if (shift <= maxResidualModules * moduleSize) continue;

        pixels[i][j] = predicted;
        found[i][j] = false;
        anchors.removeWhere((a) => a.module == module);
      }
    }
  }

  ModuleMapper? piecewiseMapper() {
    final k = _lines.length;
    if (k < 2) return null;

    final cells = <List<PerspectiveTransform>>[];
    for (var i = 0; i < k - 1; i++) {
      final row = <PerspectiveTransform>[];
      for (var j = 0; j < k - 1; j++) {
        final t = _cellTransform(i, j);
        if (t == null) return null;
        row.add(t);
      }
      cells.add(row);
    }

    Point map(double mx, double my) {
      return cells[_cellOf(my)][_cellOf(mx)].apply(mx, my);
    }

    assert(_mapsEveryCentreToItsPixel(map));
    return map;
  }

  PerspectiveTransform? _cellTransform(int i, int j) {
    return PerspectiveTransform.fromPoints(
      [
        moduleCentre(i, j),
        moduleCentre(i, j + 1),
        moduleCentre(i + 1, j + 1),
        moduleCentre(i + 1, j),
      ],
      [
        _pixels[i][j],
        _pixels[i][j + 1],
        _pixels[i + 1][j + 1],
        _pixels[i + 1][j],
      ],
    );
  }

  int _cellOf(double moduleCoordinate) {
    final k = _lines.length;
    var c = 0;
    while (c < k - 2 && moduleCoordinate >= _lines[c + 1]) {
      c++;
    }
    return c;
  }

  bool _mapsEveryCentreToItsPixel(ModuleMapper map) {
    for (var i = 0; i < _lines.length; i++) {
      for (var j = 0; j < _lines.length; j++) {
        final module = moduleCentre(i, j);
        final mapped = map(module.x, module.y);
        if (mapped.distanceTo(_pixels[i][j]) > 1e-6) return false;
      }
    }
    return true;
  }

  static List<_Cell> _outwardOrder(int k) {
    final order = <_Cell>[];
    for (var i = 0; i < k; i++) {
      for (var j = 0; j < k; j++) {
        order.add(_Cell(i, j));
      }
    }
    order.sort((a, b) {
      final byDistance = (a.row + a.column).compareTo(b.row + b.column);
      if (byDistance != 0) return byDistance;
      return a.row.compareTo(b.row);
    });
    return order;
  }

  static Point _predict(
    List<_Anchor> anchors,
    Point module,
    double moduleSize,
  ) {
    if (anchors.length >= minAnchorsForHomography) {
      final r = _predictByHomography(anchors, module, moduleSize);
      if (r != null) return r;
    }
    return _affine(anchors[0], anchors[1], anchors[2], module);
  }

  static Point? _predictByHomography(
    List<_Anchor> anchors,
    Point module,
    double moduleSize,
  ) {
    final modules = <Point>[];
    final pixels = <Point>[];
    final weights = <double>[];
    for (final a in anchors) {
      final distance = a.module.distanceTo(module) / anchorFalloffModules;
      modules.add(a.module);
      pixels.add(a.pixel);
      weights.add(a.weight / (1 + distance * distance));
    }

    final h = HomographyFit.robust(
      modules,
      pixels,
      weights: weights,
      maxResidualPixels: maxResidualModules * moduleSize,
    );
    if (h == null) return null;

    final r = h.apply(module.x, module.y);
    if (!r.x.isFinite || !r.y.isFinite) return null;
    return r;
  }

  static Point _affine(_Anchor a, _Anchor b, _Anchor c, Point m) {
    final u = b.module - a.module;
    final v = c.module - a.module;
    final w = m - a.module;
    final det = u.cross(v);
    final s = w.cross(v) / det;
    final t = u.cross(w) / det;
    return a.pixel + (b.pixel - a.pixel) * s + (c.pixel - a.pixel) * t;
  }
}
