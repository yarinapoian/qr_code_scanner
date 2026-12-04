import '../common/bit_matrix.dart';
import '../common/geometry.dart';
import '../common/module_geometry.dart';
import 'finder_selection.dart';
import 'grid_sampler.dart';
import 'homography_fit.dart';
import 'perspective_transform.dart';

enum FinderEdge { inner, outer }

class ModuleWindow {
  const ModuleWindow(this.left, this.top, this.right, this.bottom);

  final int left;

  final int top;

  final int right;

  final int bottom;
}

/// Pairs of a module position and its measured pixel position:
/// `modulePoints[i]` belongs to `pixelPoints[i]`. The first
/// `ModuleGeometry.finderSeedCount` pairs are the finder centres.
class Correspondences {
  final List<Point> modulePoints = [];

  final List<Point> pixelPoints = [];

  int get length => modulePoints.length;

  void add({required Point module, required Point pixel}) {
    modulePoints.add(module);
    pixelPoints.add(pixel);
  }

  bool isFinderCentre(int index) => index < ModuleGeometry.finderSeedCount;
}

class FinderEdgeEstimator {
  const FinderEdgeEstimator(this.image);

  final BitMatrix image;

  static const double stepPixels = 0.25;

  static const int minPairsForEstimate = 8;

  static const double maxEdgeDistanceModules = 8;

  static const int minModuleEdges = 12;

  static const double maxEdgeResidualModules = 0.5;

  PerspectiveTransform? estimate(FinderTriplet t, int dim, double moduleSize) {
    final seeds = correspondences(t, dim, moduleSize);
    if (seeds.length < minPairsForEstimate) return null;

    final first = HomographyFit.leastSquares(
      seeds.modulePoints,
      seeds.pixelPoints,
    );
    if (first == null) return null;

    final refined = refineWithTiming(first, dim, seeds);
    return refined ?? first;
  }

  PerspectiveTransform? refineWithTiming(
    PerspectiveTransform estimate,
    int dim,
    Correspondences seeds,
  ) {
    final n = dim.toDouble();
    final modules = List<Point>.of(seeds.modulePoints);
    final pixels = List<Point>.of(seeds.pixelPoints);
    var added = 0;
    for (final horizontal in [true, false]) {
      final boundaries = _timingBoundaries(estimate, n, horizontal);
      if (boundaries == null) continue;

      for (var i = 0; i < boundaries.length; i++) {
        final along = ModuleGeometry.finderWidth + i;
        const across = ModuleGeometry.timingLine;
        if (horizontal) {
          modules.add(Point(along, across));
        } else {
          modules.add(Point(across, along));
        }
        pixels.add(boundaries[i]);
      }
      added += boundaries.length;
    }
    if (added == 0) return null;
    return HomographyFit.leastSquares(modules, pixels);
  }

  List<Point>? _timingBoundaries(
    PerspectiveTransform t,
    double n,
    bool horizontal,
  ) {
    const line = ModuleGeometry.timingLine;
    final a = horizontal ? t.apply(5, line) : t.apply(line, 5);
    final b = horizontal ? t.apply(n - 5, line) : t.apply(line, n - 5);
    final len = a.distanceTo(b);
    if (!len.isFinite || len < 1) return null;

    final steps = (len / stepPixels).ceil();
    final out = <Point>[];
    bool? last;
    Point? lastPoint;
    for (var s = 0; s <= steps; s++) {
      final p = Point(
        a.x + (b.x - a.x) * s / steps,
        a.y + (b.y - a.y) * s / steps,
      );
      final x = p.x.floor();
      final y = p.y.floor();
      if (!image.contains(x, y)) return null;
      final dark = image.get(x, y);
      if (last != null && dark != last) {
        out.add(Point((p.x + lastPoint!.x) / 2, (p.y + lastPoint.y) / 2));
      }
      last = dark;
      lastPoint = p;
    }
    return out.length == n - 13 ? out : null;
  }

  Correspondences correspondences(FinderTriplet t, int dim, double moduleSize) {
    final n = dim.toDouble();
    final tl = t.topLeft.point;
    final tr = t.topRight.point;
    final bl = t.bottomLeft.point;
    const c = ModuleGeometry.finderCentre;
    const w = ModuleGeometry.finderWidth;
    final far = ModuleGeometry.farFinderCentre(dim);
    final out = Correspondences();
    out.add(module: const Point(c, c), pixel: tl);
    out.add(module: Point(far, c), pixel: tr);
    out.add(module: Point(c, far), pixel: bl);

    final maxLength = maxEdgeDistanceModules * moduleSize;
    void edge(Point centre, Point towards, FinderEdge which, Point module) {
      final p = edgePoint(centre, towards, which, maxLength);
      if (p != null) out.add(module: module, pixel: p);
    }

    edge(tl, tr, FinderEdge.inner, const Point(w, c));
    edge(tl, tr, FinderEdge.outer, const Point(0, c));
    edge(tl, bl, FinderEdge.inner, const Point(c, w));
    edge(tl, bl, FinderEdge.outer, const Point(c, 0));
    edge(tr, tl, FinderEdge.inner, Point(n - w, c));
    edge(tr, tl, FinderEdge.outer, Point(n, c));
    edge(tr, bl, FinderEdge.inner, Point(n - w, w));
    edge(tr, bl, FinderEdge.outer, Point(n, 0));
    edge(bl, tl, FinderEdge.inner, Point(c, n - w));
    edge(bl, tl, FinderEdge.outer, Point(c, n));
    edge(bl, tr, FinderEdge.inner, Point(w, n - w));
    edge(bl, tr, FinderEdge.outer, Point(0, n));
    return out;
  }

  Point? edgePoint(
    Point centre,
    Point towards,
    FinderEdge which,
    double maxLength,
  ) {
    final len = (towards - centre).length;
    if (len == 0) return null;
    final sign = which == FinderEdge.inner ? 1 : -1;
    final d = (towards - centre) * (sign / len);

    var state = 0;
    Point? lastDark;
    for (var s = 0.0; s <= maxLength; s += stepPixels) {
      final p = centre + d * s;
      final x = p.x.floor();
      final y = p.y.floor();
      if (!image.contains(x, y)) return null;
      final dark = image.get(x, y);
      switch (state) {
        case 0:
          if (!dark) state = 1;
        case 1:
          if (dark) state = 2;
        case 2:
          if (dark) {
            lastDark = p;
          } else {
            final end = lastDark ?? p;
            return Point((end.x + p.x) / 2, (end.y + p.y) / 2);
          }
      }
    }
    return null;
  }

  PerspectiveTransform? fitModuleEdges(
    ModuleMapper map,
    BitMatrix modules,
    ModuleWindow window,
  ) {
    final moduleSize = map(0, 0).distanceTo(map(1, 0));
    final found = Correspondences();
    for (var y = window.top; y < window.bottom; y++) {
      for (var x = window.left; x < window.right; x++) {
        if (x + 1 < window.right) {
          _addModuleEdge(map, modules, found, x, y, 1, 0);
        }
        if (y + 1 < window.bottom) {
          _addModuleEdge(map, modules, found, x, y, 0, 1);
        }
      }
    }
    if (found.length < minModuleEdges) return null;

    return HomographyFit.robust(
      found.modulePoints,
      found.pixelPoints,
      maxResidualPixels: maxEdgeResidualModules * moduleSize,
    );
  }

  void _addModuleEdge(
    ModuleMapper map,
    BitMatrix modules,
    Correspondences found,
    int x,
    int y,
    int dx,
    int dy,
  ) {
    final fromDark = modules.get(x, y);
    if (fromDark == modules.get(x + dx, y + dy)) return;

    final from = map(x + 0.5, y + 0.5);
    final to = map(x + dx + 0.5, y + dy + 0.5);
    final edge = _singleTransition(from, to, fromDark);
    if (edge == null) return;

    final module = Point(x + 0.5 + dx * 0.5, y + 0.5 + dy * 0.5);
    found.add(module: module, pixel: edge);
  }

  Point? _singleTransition(Point from, Point to, bool fromDark) {
    final length = from.distanceTo(to);
    if (!length.isFinite || length < 1) return null;

    final steps = (length / stepPixels).ceil();
    Point? previous;
    Point? edge;
    for (var s = 0; s <= steps; s++) {
      final p = from + (to - from) * (s / steps);
      final px = p.x.floor();
      final py = p.y.floor();
      if (!image.contains(px, py)) return null;

      final dark = image.get(px, py);
      if (s == 0 && dark != fromDark) return null;
      if (previous != null && dark != fromDark && edge == null) {
        edge = Point((p.x + previous.x) / 2, (p.y + previous.y) / 2);
      }
      if (edge != null && dark == fromDark) return null;
      previous = p;
    }
    return edge;
  }
}
