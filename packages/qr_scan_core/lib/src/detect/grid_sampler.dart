import '../common/bit_matrix.dart';
import '../common/geometry.dart';
import 'perspective_transform.dart';

typedef ModuleMapper = Point Function(double mx, double my);

abstract final class GridSampler {
  static const double edgeTolerancePixels = 2;

  static const double maxOutsideShare = 0.2;

  static BitMatrix? sample(BitMatrix image, int dimension, ModuleMapper map) {
    final out = BitMatrix.square(dimension);
    var outside = 0;
    final w = image.width;
    final h = image.height;

    for (var y = 0; y < dimension; y++) {
      for (var x = 0; x < dimension; x++) {
        final p = map(x + 0.5, y + 0.5);
        if (!p.x.isFinite || !p.y.isFinite) return null;

        var px = p.x.floor();
        var py = p.y.floor();
        if (px < 0 || py < 0 || px >= w || py >= h) {
          if (p.x >= -edgeTolerancePixels &&
              p.y >= -edgeTolerancePixels &&
              p.x < w + edgeTolerancePixels &&
              p.y < h + edgeTolerancePixels) {
            px = px.clamp(0, w - 1);
            py = py.clamp(0, h - 1);
          } else {
            outside++;
            continue;
          }
        }

        if (image.get(px, py)) out.set(x, y);
      }
    }

    if (outside > dimension * dimension * maxOutsideShare) return null;
    return out;
  }

  static ModuleMapper global(PerspectiveTransform t) => t.apply;
}
