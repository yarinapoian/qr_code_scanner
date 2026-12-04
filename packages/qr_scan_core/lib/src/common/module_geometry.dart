/// Module coordinates of a symbol: the origin is the outer top-left corner,
/// one unit is one module, and the centre of module k is at k + 0.5. A finder
/// centre is therefore at 3.5, the timing line at 6.5.
abstract final class ModuleGeometry {
  static const double finderCentre = 3.5;

  static const double finderWidth = 7;

  static const double timingLine = 6.5;

  static const double alignmentCentreFromFarEdge = 6.5;

  static const int finderSeedCount = 3;

  static double moduleCentre(int index) => index + 0.5;

  static double farFinderCentre(int dimension) => dimension - finderCentre;

  static double farAlignmentCentre(int dimension) {
    return dimension - alignmentCentreFromFarEdge;
  }

  /// True for the three alignment positions that lie under a finder pattern.
  static bool alignmentOverlapsFinder(int row, int column, int count) {
    final last = count - 1;
    final topLeft = row == 0 && column == 0;
    final topRight = row == 0 && column == last;
    final bottomLeft = row == last && column == 0;
    return topLeft || topRight || bottomLeft;
  }
}
