import 'dart:math' as math;

import '../common/bit_matrix.dart';
import '../common/geometry.dart';
import '../common/module_geometry.dart';
import '../common/results.dart';
import '../common/version.dart';
import 'alignment_grid.dart';
import 'alignment_pattern.dart';
import 'finder_edges.dart';
import 'finder_selection.dart';
import 'grid_sampler.dart';
import 'perspective_transform.dart';
import 'timing_pattern.dart';

class DetectedSymbol {
  const DetectedSymbol({
    required this.modules,
    required this.corners,
    required this.map,
    required this.piecewise,
  });

  final BitMatrix modules;

  final Quad corners;

  final ModuleMapper map;

  final bool piecewise;

  int get dimension => modules.width;
}

sealed class Detection {
  const Detection();
}

final class DetectionSampled extends Detection {
  const DetectionSampled(this.candidates);

  final List<DetectedSymbol> candidates;
}

final class DetectionRejected extends Detection {
  const DetectionRejected(this.failure);

  final ScanFailure failure;
}

class _Mapping {
  const _Mapping(this.map, this.transform, {this.piecewise = false});

  _Mapping.global(PerspectiveTransform t) : this(GridSampler.global(t), t);

  final ModuleMapper map;
  final PerspectiveTransform transform;
  final bool piecewise;
}

class Detector {
  Detector(this.image);

  final BitMatrix image;

  static const List<double> alignmentAllowancesModules = [4, 8, 16];

  static const double minModulePixels = 1;

  static const int maxTimingDisagreementModules = 16;

  static const double ambiguousSizeModules = 2;

  Detection detect(FinderTriplet triplet, {int? dimension}) {
    final moduleSize = estimateModuleSize(triplet);
    if (moduleSize == null) {
      return const DetectionRejected(
        GeometryRejected('module size below 1 px'),
      );
    }

    final List<int> sizes;
    if (dimension != null) {
      sizes = [dimension];
    } else {
      sizes = candidateDimensions(triplet, moduleSize);
    }
    if (sizes.isEmpty) {
      return const DetectionRejected(GeometryRejected('no valid symbol size'));
    }

    final out = <DetectedSymbol>[];
    ScanFailure failure = const GeometryRejected('degenerate geometry');
    for (final size in sizes) {
      final version = Version.forSize(size);
      if (version == null) continue;

      final symbols = _sample(triplet, version, moduleSize);
      if (symbols.isEmpty) {
        failure = const GeometryRejected('symbol extends beyond the image');
      }
      out.addAll(symbols);
    }
    if (out.isEmpty) return DetectionRejected(failure);
    return DetectionSampled(out);
  }

  List<DetectedSymbol> _sample(
    FinderTriplet t,
    Version version,
    double moduleSize,
  ) {
    final affine = globalTransform(t, null, version.size);
    if (affine == null) return const [];

    final List<_Mapping> mappings;
    if (version.hasVersionInfo) {
      mappings = _alignmentGridMappings(t, version, moduleSize);
    } else if (version.alignmentCenters.isNotEmpty) {
      mappings = _oneAlignmentMappings(t, version, moduleSize, affine);
    } else {
      mappings = _noAlignmentMappings(t, version, moduleSize, affine);
    }

    final out = <DetectedSymbol>[];
    for (final m in mappings) {
      final modules = GridSampler.sample(image, version.size, m.map);
      if (modules == null) continue;
      out.add(
        DetectedSymbol(
          modules: modules,
          corners: _corners(m.map, version.size),
          map: m.map,
          piecewise: m.piecewise,
        ),
      );
    }
    return out;
  }

  List<_Mapping> _alignmentGridMappings(
    FinderTriplet t,
    Version version,
    double moduleSize,
  ) {
    final finder = AlignmentPatternFinder(image, moduleSize);
    final grid = AlignmentGrid.discover(
      finder,
      version,
      t,
      FinderEdgeEstimator(image),
      moduleSize,
    );
    final last = grid.lineCount - 1;
    final bottomRight =
        grid.found(last, last) ??
        _searchBottomRight(finder, grid.predictedOrFound(last, last));

    final global = globalTransform(t, bottomRight, version.size);
    if (global == null) return const [];

    final out = <_Mapping>[];
    final piecewise = grid.piecewiseMapper();
    if (piecewise != null) {
      out.add(_Mapping(piecewise, global, piecewise: true));
    }
    out.add(_Mapping.global(global));
    return out;
  }

  List<_Mapping> _oneAlignmentMappings(
    FinderTriplet t,
    Version version,
    double moduleSize,
    PerspectiveTransform affine,
  ) {
    final dim = version.size;
    final finder = AlignmentPatternFinder(image, moduleSize);
    final far = ModuleGeometry.farAlignmentCentre(dim);
    final bottomRight = _searchBottomRight(finder, affine.apply(far, far));

    final out = <_Mapping>[];
    if (bottomRight != null) {
      final withAlignment = globalTransform(t, bottomRight, dim);
      if (withAlignment != null) out.add(_Mapping.global(withAlignment));
    }
    out.add(_Mapping.global(affine));
    if (bottomRight == null) {
      final edges = FinderEdgeEstimator(image).estimate(t, dim, moduleSize);
      if (edges != null) out.add(_Mapping.global(edges));
    }
    return out;
  }

  List<_Mapping> _noAlignmentMappings(
    FinderTriplet t,
    Version version,
    double moduleSize,
    PerspectiveTransform affine,
  ) {
    final out = <_Mapping>[];
    final estimator = FinderEdgeEstimator(image);
    final edges = estimator.estimate(t, version.size, moduleSize);
    if (edges != null) out.add(_Mapping.global(edges));
    out.add(_Mapping.global(affine));
    return out;
  }

  static const int cornerWindowModules = 25;

  Quad refinedCorners(DetectedSymbol symbol) {
    final n = symbol.dimension;
    final w = n < cornerWindowModules ? n : cornerWindowModules;
    final far = n - w;
    final d = n.toDouble();
    final q = symbol.corners;
    return Quad(
      _refinedCorner(symbol, ModuleWindow(0, 0, w, w), 0, 0, q.topLeft),
      _refinedCorner(symbol, ModuleWindow(far, 0, n, w), d, 0, q.topRight),
      _refinedCorner(symbol, ModuleWindow(far, far, n, n), d, d, q.bottomRight),
      _refinedCorner(symbol, ModuleWindow(0, far, w, n), 0, d, q.bottomLeft),
    );
  }

  Point _refinedCorner(
    DetectedSymbol symbol,
    ModuleWindow window,
    double moduleX,
    double moduleY,
    Point fallback,
  ) {
    final fit = FinderEdgeEstimator(image)
        .fitModuleEdges(symbol.map, symbol.modules, window);
    if (fit == null) return fallback;

    final p = fit.apply(moduleX, moduleY);
    if (!p.x.isFinite || !p.y.isFinite) return fallback;
    return p;
  }

  static Quad _corners(ModuleMapper map, int dim) {
    final d = dim.toDouble();
    return Quad(map(0, 0), map(d, 0), map(d, d), map(0, d));
  }

  Point? _searchBottomRight(AlignmentPatternFinder finder, Point estimate) {
    for (final allowance in alignmentAllowancesModules) {
      final p = finder.find(estimate.x, estimate.y, allowance);
      if (p != null) return p;
    }
    return null;
  }

  static PerspectiveTransform? globalTransform(
    FinderTriplet t,
    Point? alignment,
    int dim,
  ) {
    final tl = t.topLeft.point;
    final tr = t.topRight.point;
    final bl = t.bottomLeft.point;
    const c = ModuleGeometry.finderCentre;
    final far = ModuleGeometry.farFinderCentre(dim);

    Point brModule = Point(far, far);
    Point brPixel = tr - tl + bl;
    if (alignment != null) {
      final a = ModuleGeometry.farAlignmentCentre(dim);
      brModule = Point(a, a);
      brPixel = alignment;
    }

    return PerspectiveTransform.fromPoints(
      [const Point(c, c), Point(far, c), brModule, Point(c, far)],
      [tl, tr, brPixel, bl],
    );
  }

  double? estimateModuleSize(FinderTriplet t) {
    final size = _measuredModuleSize(t);
    if (!size.isFinite || size < minModulePixels) return null;
    return size;
  }

  double _measuredModuleSize(FinderTriplet t) {
    final a = _moduleSizeAlong(t.topLeft.point, t.topRight.point);
    final b = _moduleSizeAlong(t.topLeft.point, t.bottomLeft.point);
    if (a == null && b == null) return t.moduleSize;
    if (a == null) return b!;
    if (b == null) return a;
    return (a + b) / 2;
  }

  double? _moduleSizeAlong(Point from, Point to) {
    final atFrom = _finderWidth(from, to);
    final atTo = _finderWidth(to, from);
    const width = ModuleGeometry.finderWidth;
    if (atFrom == null && atTo == null) return null;
    if (atFrom == null) return atTo! / width;
    if (atTo == null) return atFrom / width;
    return (atFrom + atTo) / (2 * width);
  }

  double? _finderWidth(Point centre, Point to) {
    final fromX = centre.x.floor();
    final fromY = centre.y.floor();
    final toX = to.x.floor();
    final toY = to.y.floor();
    final forward = _darkLightDarkLength(fromX, fromY, toX, toY);
    if (forward == null) return null;

    var scale = 1.0;
    var backX = fromX - (toX - fromX);
    if (backX < 0) {
      scale = fromX / (fromX - backX);
      backX = 0;
    } else if (backX >= image.width) {
      scale = (image.width - 1 - fromX) / (backX - fromX);
      backX = image.width - 1;
    }

    var backY = (fromY - (toY - fromY) * scale).floor();
    scale = 1.0;
    if (backY < 0) {
      scale = fromY / (fromY - backY);
      backY = 0;
    } else if (backY >= image.height) {
      scale = (image.height - 1 - fromY) / (backY - fromY);
      backY = image.height - 1;
    }
    backX = (fromX + (backX - fromX) * scale).floor();

    final backward = _darkLightDarkLength(fromX, fromY, backX, backY);
    if (backward == null) return null;
    return forward + backward - 1;
  }

  double? _darkLightDarkLength(int fromX, int fromY, int toX, int toY) {
    final steep = (toY - fromY).abs() > (toX - fromX).abs();
    var fx = fromX;
    var fy = fromY;
    var tx = toX;
    var ty = toY;
    if (steep) {
      fx = fromY;
      fy = fromX;
      tx = toY;
      ty = toX;
    }

    final dx = (tx - fx).abs();
    final dy = (ty - fy).abs();
    final xStep = fx < tx ? 1 : -1;
    final yStep = fy < ty ? 1 : -1;
    var error = -dx ~/ 2;
    var y = fy;
    var state = 0;

    for (var x = fx; x != tx + xStep; x += xStep) {
      final px = steep ? y : x;
      final py = steep ? x : y;
      if (!image.contains(px, py)) break;

      final expectDark = state != 1;
      if (image.get(px, py) != expectDark) {
        if (state == 2) return _distance(x, y, fx, fy);
        state++;
      }

      error += dy;
      if (error > 0) {
        if (y == ty) break;
        y += yStep;
        error -= dx;
      }
    }
    if (state == 2) return _distance(tx + xStep, ty, fx, fy);
    return null;
  }

  static double _distance(int ax, int ay, int bx, int by) {
    final dx = (ax - bx).toDouble();
    final dy = (ay - by).toDouble();
    return math.sqrt(dx * dx + dy * dy);
  }

  static List<int> estimateDimensions(FinderTriplet t, double moduleSize) {
    final across = t.topLeft.point.distanceTo(t.topRight.point) / moduleSize;
    final down = t.topLeft.point.distanceTo(t.bottomLeft.point) / moduleSize;
    final raw = (across + down) / 2 + ModuleGeometry.finderWidth;
    const slack = 4;
    if (raw < Version.minSize - slack || raw > Version.maxSize + slack) {
      return const [];
    }

    final version = (raw - Version.sizeOf(0)) / 4;
    final below = Version.sizeOf(_clampVersion(version.floor()));
    final above = Version.sizeOf(_clampVersion(version.ceil()));
    if (below == above) return [below];

    final dBelow = (raw - below).abs();
    final dAbove = (raw - above).abs();
    final nearer = dBelow <= dAbove ? below : above;
    final farther = dBelow <= dAbove ? above : below;
    if ((dBelow - dAbove).abs() < ambiguousSizeModules) {
      return [nearer, farther];
    }
    return [nearer];
  }

  static int _clampVersion(int v) {
    if (v < Version.minNumber) return Version.minNumber;
    if (v > Version.maxNumber) return Version.maxNumber;
    return v;
  }

  List<int> candidateDimensions(FinderTriplet t, double moduleSize) {
    final estimated = estimateDimensions(t, moduleSize);
    final row = _timingRow(t, moduleSize);
    final column = _timingColumn(t, moduleSize);

    final out = <int>[];
    void add(int? d) {
      if (d == null || out.contains(d)) return;
      if (estimated.isEmpty) {
        out.add(d);
        return;
      }
      final disagreement = (d - estimated.first).abs();
      if (disagreement > maxTimingDisagreementModules) return;
      out.add(d);
    }

    if (row != null && row == column) add(row);
    add(row);
    add(column);
    for (final d in estimated) {
      add(d);
    }
    return out;
  }

  int? _timingRow(FinderTriplet t, double moduleSize) {
    final reader = TimingPatternReader(image);
    return reader.read(
      t.topLeft.point,
      t.topRight.point,
      t.bottomLeft.point,
      moduleSize,
    );
  }

  int? _timingColumn(FinderTriplet t, double moduleSize) {
    final reader = TimingPatternReader(image);
    return reader.read(
      t.topLeft.point,
      t.bottomLeft.point,
      t.topRight.point,
      moduleSize,
    );
  }

  bool hasTimingPatterns(FinderTriplet t) {
    final moduleSize = estimateModuleSize(t);
    if (moduleSize == null) return false;
    return _timingRow(t, moduleSize) != null &&
        _timingColumn(t, moduleSize) != null;
  }

  List<FinderTriplet> rankTriplets(List<FinderTriplet> triplets) {
    final withTiming = <FinderTriplet>[];
    final without = <FinderTriplet>[];
    for (final t in triplets) {
      if (hasTimingPatterns(t)) {
        withTiming.add(t);
      } else {
        without.add(t);
      }
    }
    return withTiming + without;
  }
}
