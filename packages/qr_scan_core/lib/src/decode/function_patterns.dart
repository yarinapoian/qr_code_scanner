import '../common/bit_matrix.dart';
import '../common/module_geometry.dart';
import '../common/version.dart';

/// Read-only view of the function-pattern modules of one version.
extension type const FunctionPatternMap._(BitMatrix _cells) {
  bool isFunction(int x, int y) => _cells.get(x, y);

  int get functionModuleCount => _cells.popCount;
}

abstract final class FunctionPatterns {
  static final Map<int, FunctionPatternMap> _cache = {};

  static FunctionPatternMap forVersion(Version version) {
    return _cache.putIfAbsent(
      version.number,
      () => FunctionPatternMap._(_build(version)),
    );
  }

  static BitMatrix _build(Version version) {
    final n = version.size;
    final m = BitMatrix.square(n);

    m.setRegion(0, 0, 9, 9);
    m.setRegion(n - 8, 0, 8, 9);
    m.setRegion(0, n - 8, 9, 8);

    final c = version.alignmentCenters;
    for (var i = 0; i < c.length; i++) {
      for (var j = 0; j < c.length; j++) {
        if (ModuleGeometry.alignmentOverlapsFinder(i, j, c.length)) continue;
        m.setRegion(c[j] - 2, c[i] - 2, 5, 5);
      }
    }

    m.setRegion(6, 9, 1, n - 17);
    m.setRegion(9, 6, n - 17, 1);

    if (version.hasVersionInfo) {
      m.setRegion(n - 11, 0, 3, 6);
      m.setRegion(0, n - 11, 6, 3);
    }
    return m;
  }

  static int dataModuleCount(Version version) {
    final n = version.size;
    return n * n - forVersion(version).functionModuleCount;
  }
}
